<?php

namespace App\Http\Controllers;

use App\Http\Controllers\Controller;
use Illuminate\Http\Request;
use App\Services\FirebaseService;
use App\Models\ScheduledNotification;
use App\Models\ScheduledNotificationRecipient;
use App\Models\Client;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Cache;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Validator;

class ScheduledNotificationController extends Controller
{
    private FirebaseService $firebase;

    public function __construct()
    {
        $this->firebase = new FirebaseService();
    }

    private function noValidTokensResponse(string $message, array $fcmResult, ?string $imagePath = null): JsonResponse
    {
        DB::rollBack();

        if ($imagePath) {
            \Storage::disk('public')->delete($imagePath);
        }

        return response()->json([
            'success' => false,
            'message' => $message,
            'fcm_result' => $fcmResult,
        ]);
    }

    private function firebaseAuthErrorResponse(?string $imagePath = null): JsonResponse
    {
        DB::rollBack();

        if ($imagePath) {
            \Storage::disk('public')->delete($imagePath);
        }

        return response()->json([
            'success' => false,
            'message' => '❌ تعذر إرسال الإشعارات لأن إعدادات Firebase على الخادم غير صحيحة.',
            'error' => 'FCM server authentication failed.',
            'hint' => '❌ تأكد من ملف Service Account وصلاحيات Firebase Cloud Messaging API.',
        ], 502);
    }

    private function senderMismatchResponse(array $clientIds, ?string $imagePath = null): JsonResponse
    {
        DB::rollBack();

        if ($imagePath) {
            \Storage::disk('public')->delete($imagePath);
        }

        if (!empty($clientIds)) {
            Client::whereIn('id', $clientIds)->update(['fcm_token' => null]);
        }

        return response()->json([
            'success' => false,
            'message' => '❌ تعذر إرسال الإشعار لأن FCM token لا يطابق مشروع Firebase الحالي.',
            'error' => 'FCM token sender mismatch.',
            'hint' => '❌ اطلب من العميل تحديث التطبيق أو إعادة تسجيل FCM token.',
            'invalid_client_ids' => $clientIds,
        ], 422);
    }

    /**
     * Response for invalid tokens (not registered, expired, mismatched).
     * Tokens are automatically deleted from the database.
     * Clients should reinstall app or log in again to refresh tokens.
     *
     * @param array $invalidTokens Array of client IDs with invalid tokens
     * @param array $stats Statistics about the operation
     * @param string|null $imagePath Path to uploaded image to clean up
     * @return JsonResponse
     */
    private function invalidTokenResponse(array $invalidTokens, array $stats, ?string $imagePath = null): JsonResponse
    {
        DB::rollBack();

        if ($imagePath) {
            \Storage::disk('public')->delete($imagePath);
        }

        // Delete invalid tokens from the database
        // These tokens are either:
        // 1. From old Firebase projects (SenderId mismatch) - require app reinstall
        // 2. From unregistered devices - require token refresh
        // 3. From expired sessions - require user to log in again
        if (!empty($invalidTokens)) {
            Client::whereIn('id', $invalidTokens)->update(['fcm_token' => null]);
        }

        return response()->json([
            'success' => false,
            'message' => '❌ تم حذف بعض الرموز غير الصحيحة من النظام.',
            'error' => 'Invalid FCM tokens detected and removed.',
            'hint' => '❌ اطلب من العملاء بإعادة تثبيت التطبيق أو تسجيل الدخول مجددًا.',
            'stats' => $stats,
            'deleted_token_count' => count($invalidTokens),
            'invalid_client_ids' => $invalidTokens,
        ], 422);
    }

    // get client notifications
    public function getClientNotifications()
    {
        $authUser = auth()->user();
        $client = Client::where('user_id', $authUser->id)->first();

        if (!$client) {
            return response()->json([
                'success' => false,
                'message' => 'Client profile not found for this user.'
            ], 404);
        }

        $notifications = ScheduledNotification::query()
            ->where('sent', true)
            ->where('send_at', '<=', now())
            ->where(function ($query) use ($client) {
                $query->whereHas('recipients', function ($recipientQuery) use ($client) {
                    $recipientQuery->where('client_id', $client->id);
                })->orWhereDoesntHave('recipients');
            })
            ->with(['recipients' => function ($query) use ($client) {
                $query->where('client_id', $client->id)
                    ->select('id', 'notification_id', 'client_id', 'read_at', 'delivered_at');
            }])
            ->orderBy('created_at', 'desc')
            ->get()
            ->map(function ($notification) {
                $recipient = $notification->recipients->first();
                $notification->setAttribute('read_at', optional($recipient)->read_at);
                $notification->setAttribute('delivered_at', optional($recipient)->delivered_at);
                $notification->setAttribute('is_read', (bool) optional($recipient)->read_at);
                $notification->unsetRelation('recipients');

                return $notification;
            });

        return response()->json($notifications);
    }

    public function markAsRead(int $notificationId)
    {
        $authUser = auth()->user();
        $client = Client::where('user_id', $authUser->id)->first();

        if (!$client) {
            return response()->json([
                'success' => false,
                'message' => 'Client profile not found for this user.'
            ], 404);
        }

        $notification = ScheduledNotification::query()
            ->where('id', $notificationId)
            ->where('sent', true)
            ->where('send_at', '<=', now())
            ->where(function ($query) use ($client) {
                $query->whereHas('recipients', function ($recipientQuery) use ($client) {
                    $recipientQuery->where('client_id', $client->id);
                })->orWhereDoesntHave('recipients');
            })
            ->first();

        if (!$notification) {
            return response()->json([
                'success' => false,
                'message' => 'Notification not found.'
            ], 404);
        }

        $recipient = ScheduledNotificationRecipient::updateOrCreate(
            [
                'notification_id' => $notification->id,
                'client_id' => $client->id,
            ],
            [
                'delivered_at' => now(),
                'read_at' => now(),
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'Notification marked as read.',
            'recipient' => $recipient,
        ]);
    }
    public function index()
    {
        $notifications = ScheduledNotification::query()
            ->with(['recipients:id,notification_id,client_id'])
            ->orderBy('created_at', 'desc')
            ->get()
            ->map(function ($notification) {
                $recipientIds = $notification->recipients
                    ->pluck('client_id')
                    ->filter()
                    ->unique()
                    ->values();

                $notification->setAttribute('recipient_client_ids', $recipientIds);
                $notification->setAttribute('recipient_count', $recipientIds->count());
                $notification->unsetRelation('recipients');

                return $notification;
            });

        return response()->json($notifications);
    }

    
    public function store(Request $request)
    {
        $validator = Validator::make($request->all(), [
            'title' => 'required|string',
            'body'  => 'required|string',
            'data'  => 'nullable|array',
            'image' => 'nullable|image|mimes:jpeg,png,jpg,gif,svg|max:5120',
            'image_path' => 'nullable|string',
            'store_id' => 'nullable|integer|exists:business_owners,id',
            'client_id' => 'nullable|exists:clients,id',
            'client_ids' => 'nullable|array|min:1',
            'client_ids.*' => 'integer|distinct|exists:clients,id',
        ]);

        $validator->after(function ($validator) use ($request) {
            if ($request->filled('client_id') && !empty($request->client_ids)) {
                $message = 'لا يمكن إرسال client_id و client_ids معاً.';

                $validator->errors()->add('client_id', $message);
                $validator->errors()->add('client_ids', $message);
            }
        });

        $validator->validate();

        // TEMP DEBUG TRACE: remove after duplicate-request investigation is complete.
        $debugRequestId = (string) ($request->input('debug_request_id') ?? $request->header('X-Debug-Request-Id') ?? '');
        $debugRequestId = trim($debugRequestId) !== '' ? trim($debugRequestId) : 'no-debug-request-id';

        \Log::info('NotificationTrace controller entry', [
            'timestamp' => now()->toIso8601String(),
            'debug_request_id' => $debugRequestId,
            'admin_id' => optional(auth()->user())->id,
            'route' => $request->path(),
            'ip' => $request->ip(),
            'payload' => [
                'title' => (string) $request->input('title', ''),
                'body_preview' => mb_substr((string) $request->input('body', ''), 0, 120),
                'store_id' => $request->input('store_id'),
                'client_id' => $request->input('client_id'),
                'client_ids_count' => is_array($request->input('client_ids')) ? count($request->input('client_ids')) : 0,
                'has_image' => $request->hasFile('image') || $request->filled('image_path'),
            ],
        ]);

        DB::beginTransaction();

        try {
            // Firebase service is initialized in the constructor
            $imagePath = null;
            if ($request->hasFile('image')) {
                $imagePath = $request->file('image')->store('notification_images', 'public');
            } elseif ($request->filled('image_path')) {
                $existingImagePath = ltrim((string) $request->input('image_path'), '/');

                if (
                    str_starts_with($existingImagePath, 'notification_images/')
                    && 
                    \Storage::disk('public')->exists($existingImagePath)
                ) {
                    $imagePath = $existingImagePath;
                }
            }

            $data = $request->data ?? [];

            if (empty($data)) {
                $data = ['dummy' => '1'];
            }

            $data = array_merge([
                'badge' => '1',
                'screen' => 'notifications',
                'type' => 'scheduled_notification',
                'click_action' => 'FLUTTER_NOTIFICATION_CLICK',
                'channel_id' => 'orders',
                'store_id' => $request->store_id,
            ], $data);

            $data['store_id'] = $request->store_id;

            if ($imagePath) {
                $data['image_url'] = url('storage/' . $imagePath);
            }

            // Short-lived idempotency lock: prevents duplicate sends from accidental rapid re-submits.
            $dedupeClientIds = [];
            if (!empty($request->client_ids) && is_array($request->client_ids)) {
                $dedupeClientIds = array_values(array_unique(array_map('intval', $request->client_ids)));
                sort($dedupeClientIds);
            }

            $dedupePayload = [
                'sender_id' => optional(auth()->user())->id,
                'title' => trim((string) $request->title),
                'body' => trim((string) $request->body),
                'store_id' => $request->store_id ? (int) $request->store_id : null,
                'client_id' => $request->client_id ? (int) $request->client_id : null,
                'client_ids' => $dedupeClientIds,
                'image_path' => $imagePath,
                'data' => $data,
            ];

            $dedupeKey = 'scheduled_notification:send:' . sha1(json_encode($dedupePayload));
            if (!Cache::add($dedupeKey, now()->toIso8601String(), now()->addSeconds(12))) {
                DB::rollBack();

                if ($request->hasFile('image') && $imagePath) {
                    \Storage::disk('public')->delete($imagePath);
                }

                return response()->json([
                    'success' => false,
                    'message' => '⚠️ تم تجاهل طلب مكرر خلال ثوانٍ قليلة لتفادي الإرسال المكرر.',
                    'error' => 'Duplicate notification request detected.',
                ], 409);
            }

            $notification = ScheduledNotification::create([
                'title'   => $request->title,
                'body'    => $request->body,
                'image'   => $imagePath,
                'store_id' => $request->store_id,
                'send_at' => now(),
                'data'    => $data,
                'sent'    => false,
            ]);

            $result = null;

            if (!empty($request->client_ids)) {
                $clients = Client::query()
                    ->whereIn('id', $request->client_ids)
                    ->get(['id', 'fcm_token']);

                if ($clients->isEmpty()) {
                    return $this->noValidTokensResponse(
                        '❌ لا يوجد عملاء مطابقون للمعرفات المحددة.',
                        [
                            'sent_to' => 'none',
                            'requested_count' => count($request->client_ids),
                            'matched_clients_count' => 0,
                            'clients_without_token_count' => 0,
                            'invalid_tokens_removed' => 0,
                            'sent_client_ids' => [],
                        ],
                        $imagePath
                    );
                }

                $invalidTokens = [];
                $clientsWithoutTokens = [];
                $sentClientIds = [];
                $uniqueTokensCount = 0;

                $clientsByToken = $clients
                    ->filter(fn ($client) => !empty($client->fcm_token))
                    ->groupBy('fcm_token');

                $uniqueTokensCount = $clientsByToken->count();

                foreach ($clients->whereNull('fcm_token') as $client) {
                    $clientsWithoutTokens[] = $client->id;
                }

                foreach ($clientsByToken as $token => $tokenClients) {
                    $primaryClient = $tokenClients->first();

                    try {
                        \Log::info('NotificationTrace before Firebase send', [
                            'timestamp' => now()->toIso8601String(),
                            'debug_request_id' => $debugRequestId,
                            'mode' => 'selected_clients',
                            'token_prefix' => substr((string) $token, 0, 20) . '***',
                            'token_clients_count' => $tokenClients->count(),
                            'token_client_ids' => $tokenClients->pluck('id')->values()->all(),
                        ]);

                        $this->firebase->sendClientNotification($token, $request->title, $request->body, $data);

                        foreach ($tokenClients as $client) {
                            ScheduledNotificationRecipient::create([
                                'notification_id' => $notification->id,
                                'client_id' => $client->id,
                                'delivered_at' => now(),
                            ]);

                            $sentClientIds[] = $client->id;
                        }
                    } catch (\Exception $e) {
                        $errorMsg = $e->getMessage();

                        // Check if this is an invalid token (SenderId mismatch, unregistered, expired, etc.)
                        if ($this->firebase->isInvalidTokenError($errorMsg)) {
                            $affectedClientIds = $tokenClients->pluck('id')->values()->all();

                            \Log::warning('Invalid shared FCM token detected. Token will be deleted for all linked clients.', [
                                'client_ids' => $affectedClientIds,
                                'token' => substr($token, 0, 20) . '***', // Log token prefix only
                                'error' => $errorMsg,
                                'reason' => $this->firebase->isSenderIdMismatch($errorMsg)
                                    ? 'Token from old Firebase project'
                                    : 'Token is unregistered or expired'
                            ]);
                            
                            foreach ($tokenClients as $client) {
                                $client->update(['fcm_token' => null]);
                                $invalidTokens[] = $client->id;
                            }
                        } elseif ($this->firebase->isAuthConfigError($errorMsg)) {
                            // Real server-side auth/config problem - stop all processing
                            return $this->firebaseAuthErrorResponse($imagePath);
                        } else {
                            // Unexpected error - log and continue
                            \Log::error('Unexpected FCM error for client ' . $primaryClient->id, [
                                'client_id' => $primaryClient->id,
                                'error' => $errorMsg
                            ]);
                            throw $e;
                        }
                    }
                }

                if (!empty($invalidTokens)) {
                    Client::whereIn('id', array_values(array_unique($invalidTokens)))->update(['fcm_token' => null]);
                }

                $sentClientIds = array_values(array_unique($sentClientIds));
                $invalidTokens = array_values(array_unique($invalidTokens));

                if (empty($sentClientIds)) {
                    return $this->noValidTokensResponse(
                        '❌ لا يوجد عملاء محددون لديهم FCM token صالح.',
                        [
                            'sent_to' => 'none',
                            'requested_count' => count($request->client_ids),
                            'matched_clients_count' => $clients->count(),
                            'clients_without_token_count' => count($clientsWithoutTokens),
                            'invalid_tokens_removed' => count($invalidTokens),
                            'sent_client_ids' => [],
                        ],
                        $imagePath
                    );
                }

                $result = [
                    'success' => true,
                    'sent_to' => 'selected_clients',
                    'requested_count' => count($request->client_ids),
                    'matched_clients_count' => $clients->count(),
                    'sent_count' => count($sentClientIds),
                    'unique_tokens_count' => $uniqueTokensCount,
                    'clients_without_token_count' => count($clientsWithoutTokens),
                    'invalid_tokens_removed' => count($invalidTokens),
                    'sent_client_ids' => $sentClientIds,
                ];

            } elseif ($request->client_id) {
                $client = Client::find($request->client_id);

                if (!$client) {
                    return $this->noValidTokensResponse(
                        '❌ العميل المحدد غير متاح.',
                        [
                            'sent_to' => 'none',
                            'requested_count' => 1,
                            'matched_clients_count' => 0,
                            'clients_without_token_count' => 0,
                            'invalid_tokens_removed' => 0,
                            'sent_client_ids' => [],
                        ],
                        $imagePath
                    );
                }

                if (!$client->fcm_token) {
                    return $this->noValidTokensResponse(
                        '❌ العميل المحدد لا يملك FCM token صالح.',
                        [
                            'sent_to' => 'none',
                            'requested_count' => 1,
                            'matched_clients_count' => 1,
                            'clients_without_token_count' => 1,
                            'invalid_tokens_removed' => 0,
                            'sent_client_ids' => [],
                        ],
                        $imagePath
                    );
                }

                try {
                    \Log::info('NotificationTrace before Firebase send', [
                        'timestamp' => now()->toIso8601String(),
                        'debug_request_id' => $debugRequestId,
                        'mode' => 'single_client',
                        'client_id' => $client->id,
                        'token_prefix' => substr((string) $client->fcm_token, 0, 20) . '***',
                    ]);

                    $result = $this->firebase->sendClientNotification(
                        $client->fcm_token,
                        $request->title,
                        $request->body,
                        $data
                    );

                    ScheduledNotificationRecipient::create([
                        'notification_id' => $notification->id,
                        'client_id' => $client->id,
                        'delivered_at' => now(),
                    ]);

                        $result = [
                            'success' => true,
                            'sent_to' => 'single_client',
                            'requested_count' => 1,
                            'matched_clients_count' => 1,
                            'sent_count' => 1,
                            'clients_without_token_count' => 0,
                            'invalid_tokens_removed' => 0,
                            'sent_client_ids' => [$client->id],
                        ];
                } catch (\Exception $e) {
                    $errorMsg = $e->getMessage();

                    // Check if this is an invalid token that should be deleted
                    if ($this->firebase->isInvalidTokenError($errorMsg)) {
                        \Log::warning('Invalid FCM token for client ' . $client->id . '. Token will be deleted.', [
                            'client_id' => $client->id,
                            'token_prefix' => substr($client->fcm_token, 0, 20) . '***',
                            'error' => $errorMsg,
                            'reason' => $this->firebase->isSenderIdMismatch($errorMsg)
                                ? 'Token from old Firebase project (SenderId mismatch)'
                                : 'Token unregistered, expired, or invalid'
                        ]);
                        
                        $client->update(['fcm_token' => null]);
                        
                        return $this->invalidTokenResponse(
                            [$client->id],
                            [
                                'sent_to' => 'none',
                                'requested_count' => 1,
                                'matched_clients_count' => 1,
                                'sent_count' => 0,
                                'invalid_tokens_removed' => 1,
                            ],
                            $imagePath
                        );
                    } elseif ($this->firebase->isAuthConfigError($errorMsg)) {
                        return $this->firebaseAuthErrorResponse($imagePath);
                    }

                    throw $e;
                }

            } else {
                $clientsWithTokens = Client::query()
                    ->whereNotNull('fcm_token')
                    ->get(['id', 'fcm_token']);

                $tokens = $clientsWithTokens
                    ->pluck('fcm_token', 'id')
                    ->toArray();

                $clientsByToken = $clientsWithTokens->groupBy('fcm_token');
                $uniqueTokensCount = $clientsByToken->count();

                if (count($tokens) === 0) {
                    return $this->noValidTokensResponse(
                        '❌ لا يوجد عملاء لديهم FCM token صالح.',
                        [
                            'sent_to' => 'none',
                            'requested_count' => 0,
                            'matched_clients_count' => 0,
                            'clients_without_token_count' => 0,
                            'invalid_tokens_removed' => 0,
                            'sent_client_ids' => [],
                        ],
                        $imagePath
                    );
                }

                $invalidTokens = [];
                $sentClientIds = [];

                foreach ($clientsByToken as $token => $tokenClients) {
                    $primaryClientId = $tokenClients->first()->id;

                    try {
                        \Log::info('NotificationTrace before Firebase send', [
                            'timestamp' => now()->toIso8601String(),
                            'debug_request_id' => $debugRequestId,
                            'mode' => 'all_clients',
                            'token_prefix' => substr((string) $token, 0, 20) . '***',
                            'token_clients_count' => $tokenClients->count(),
                            'token_client_ids' => $tokenClients->pluck('id')->values()->all(),
                        ]);

                        $this->firebase->sendClientNotification($token, $request->title, $request->body, $data);

                        foreach ($tokenClients as $client) {
                            $sentClientIds[] = $client->id;
                        }
                    } catch (\Exception $e) {
                        $errorMsg = $e->getMessage();

                        // Check if this is an invalid token that should be deleted
                        if ($this->firebase->isInvalidTokenError($errorMsg)) {
                            $affectedClientIds = $tokenClients->pluck('id')->values()->all();

                            \Log::warning('Invalid shared FCM token detected. Token will be deleted for all linked clients.', [
                                'client_ids' => $affectedClientIds,
                                'token_prefix' => substr($token, 0, 20) . '***',
                                'error' => $errorMsg,
                                'reason' => $this->firebase->isSenderIdMismatch($errorMsg)
                                    ? 'Token from old Firebase project (SenderId mismatch)'
                                    : 'Token unregistered, expired, or invalid'
                            ]);
                            
                            foreach ($tokenClients as $client) {
                                $invalidTokens[] = $client->id;
                            }
                        } elseif ($this->firebase->isAuthConfigError($errorMsg)) {
                            // Real server-side auth/config problem - stop all processing
                            return $this->firebaseAuthErrorResponse($imagePath);
                        } else {
                            // Unexpected error - log and continue
                            \Log::error('Unexpected FCM error for client ' . $primaryClientId, [
                                'client_id' => $primaryClientId,
                                'error' => $errorMsg
                            ]);
                            throw $e;
                        }
                    }
                }

                $sentClientIds = array_values(array_unique($sentClientIds));
                $invalidTokens = array_values(array_unique($invalidTokens));

                // حذف التوكنات الغير صالحة
                if (!empty($invalidTokens)) {
                    Client::whereIn('id', $invalidTokens)->update(['fcm_token' => null]);
                }

                if (empty($sentClientIds)) {
                    return $this->noValidTokensResponse(
                        '❌ لا يوجد عملاء لديهم FCM token صالح.',
                        [
                            'sent_to' => 'none',
                            'requested_count' => count($tokens),
                            'matched_clients_count' => count($tokens),
                            'clients_without_token_count' => 0,
                            'invalid_tokens_removed' => count($invalidTokens),
                            'sent_client_ids' => [],
                        ],
                        $imagePath
                    );
                }

                $result = [
                    'success' => true,
                    'sent_to' => 'multiple_clients',
                    'requested_count' => count($tokens),
                    'matched_clients_count' => count($tokens),
                    'sent_count' => count($sentClientIds),
                    'unique_tokens_count' => $uniqueTokensCount,
                    'clients_without_token_count' => 0,
                    'invalid_tokens_removed' => count($invalidTokens),
                    'sent_client_ids' => $sentClientIds,
                ];
            }

            $notification->update(['sent' => true]);
            DB::commit();

            return response()->json([
                'success' => true,
                'message' => '✅ تم إرسال الإشعار بنجاح',
                'notification' => $notification,
                'fcm_result' => $result,
            ]);

        } catch (\Exception $e) {
            DB::rollBack();

            $errorMessage = $e->getMessage();
            $hint = '';

            if ($this->firebase->isInvalidTokenError($errorMessage)) {
                $hint = $this->firebase->isSenderIdMismatch($errorMessage)
                    ? '❌ توكن FCM من مشروع Firebase قديم. اطلب من العميل إعادة تثبيت التطبيق.'
                    : '❌ توكن FCM غير صحيح أو منتهي الصلاحية. اطلب من العميل تحديث التطبيق.';
            } elseif ($this->firebase->isApnsAuthError($errorMessage)) {
                $hint = '❌ مشكلة APNs/Web Push في Firebase (خصوصا iOS). راجع مفاتيح APNs في Firebase Console.';
            } elseif ($this->firebase->isAuthConfigError($errorMessage)) {
                $hint = '❌ مشكلة في ملف Service Account أو صلاحيات Firebase Cloud Messaging API.';
            } elseif (str_contains($errorMessage, '404')) {
                $hint = '❌ Project ID خاطئ أو Firebase Cloud Messaging API غير مفعل.';
            } else {
                $hint = '❌ خطأ عام أثناء إرسال الإشعار.';
            }

            return response()->json([
                'success' => false,
                'message' => '❌ فشل إرسال الإشعار',
                'error' => $errorMessage,
                'hint' => $hint,
            ], 500);
        }
    }
/**
 * دالة لفحص تكوين Firebase
 */
public function checkFirebaseConfig()
{
    try {
        $firebase = new FirebaseService();
        $testResult = $firebase->testConnection();
        
        return response()->json([
            'success' => $testResult['success'],
            'data' => $testResult,
            'env_project_id' => env('FIREBASE_PROJECT_ID'),
            'credentials_path' => env('FIREBASE_CREDENTIALS', 'storage/app/firebase-service-account.json')
        ]);
        
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error' => $e->getMessage()
        ], 500);
    }
}

}