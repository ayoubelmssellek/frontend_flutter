<?php

namespace App\Services;

use Google\Client as GoogleClient;
use GuzzleHttp\Client as GuzzleClient;
use GuzzleHttp\Exception\RequestException;
use Throwable;

class FirebaseService
{
    protected $projectId;
    protected $credentialsPath;
    protected $databaseUrl;

    public function __construct()
    {
        $this->credentialsPath = $this->resolveCredentialsPath();
        $this->projectId = env('FIREBASE_PROJECT_ID') ?: $this->resolveProjectIdFromCredentials();
        $this->databaseUrl = rtrim(
            env('FIREBASE_DATABASE_URL', 'https://uniqque-9ff71-default-rtdb.europe-west1.firebasedatabase.app'),
            '/'
        );
    }

    private function resolveCredentialsPath(): string
    {
        return base_path(env('FIREBASE_CREDENTIALS', 'storage/app/firebase-service-account.json'));
    }

    private function resolveProjectIdFromCredentials(): ?string
    {
        if (!is_file($this->credentialsPath)) {
            return null;
        }

        $json = json_decode(file_get_contents($this->credentialsPath), true);

        if (!is_array($json)) {
            return null;
        }

        $projectId = trim((string) ($json['project_id'] ?? ''));

        return $projectId !== '' ? $projectId : null;
    }

    private function stringifyData(array $data): array
    {
        $dataString = [];

        foreach ($data as $key => $value) {
            if ($value === null) {
                continue;
            }

            $dataString[$key] = (string) $value;
        }

        return $dataString;
    }

    public function publishDeliveryOrderAcceptedEvent(int $orderId, int $acceptedByDriverId): void
    {
        if (empty($this->databaseUrl)) {
            \Log::warning('FIREBASE_DATABASE_URL is not configured.');
            return;
        }

        try {
            $client = new GuzzleClient();
            $accessToken = $this->getAccessToken();
            $nowMs = round(microtime(true) * 1000);

            $url = "{$this->databaseUrl}/delivery_order_events/{$orderId}.json?access_token={$accessToken}";

            $client->put($url, [
                'headers' => [
                    'Content-Type' => 'application/json',
                ],
                'json' => [
                    'orderId' => (string) $orderId,
                    'order_id' => (string) $orderId,
                    'status' => 'accepted',
                    'action' => 'remove_order',
                    'acceptedByDriverId' => (string) $acceptedByDriverId,
                    'accepted_by_driver_id' => (string) $acceptedByDriverId,
                    'updatedAt' => (string) $nowMs,
                ],
            ]);

            $this->trimDeliveryOrderEvents($client, $accessToken, 50);
        } catch (\Exception $e) {
            \Log::error('RTDB delivery_order_events publish failed: ' . $e->getMessage());
        }
    }

    private function trimDeliveryOrderEvents(
        GuzzleClient $client,
        string $accessToken,
        int $keepLatest = 50
    ): void {
        if (empty($this->databaseUrl)) {
            return;
        }

        try {
            $url = "{$this->databaseUrl}/delivery_order_events.json?access_token={$accessToken}";

            $response = $client->get($url, [
                'headers' => [
                    'Content-Type' => 'application/json',
                ],
            ]);

            $events = json_decode($response->getBody(), true);

            if (!is_array($events) || count($events) <= $keepLatest) {
                return;
            }

            uasort($events, function ($a, $b) {
                $aTime = is_array($a) && isset($a['updatedAt']) ? (int) $a['updatedAt'] : 0;
                $bTime = is_array($b) && isset($b['updatedAt']) ? (int) $b['updatedAt'] : 0;

                return $bTime <=> $aTime;
            });

            $oldEvents = array_slice($events, $keepLatest, null, true);

            foreach ($oldEvents as $eventOrderId => $_) {
                $deleteUrl = "{$this->databaseUrl}/delivery_order_events/{$eventOrderId}.json?access_token={$accessToken}";

                $client->delete($deleteUrl, [
                    'headers' => [
                        'Content-Type' => 'application/json',
                    ],
                ]);
            }
        } catch (\Exception $e) {
            \Log::error('RTDB delivery_order_events trim failed: ' . $e->getMessage());
        }
    }

 

   public function sendNotification(string $token, string $title, string $body, array $data = [])
{
    $client = new GuzzleClient();
    $accessToken = $this->getAccessToken();

    $dataString = $this->stringifyData($data);

    $badge = isset($data['badge']) ? (int) $data['badge'] : 1;

    // Driver notifications do not need image.
    // Keep title/body only in notification payload so iOS can show it when app is background/killed.
    // Empty data title/body prevents old Flutter background handler from showing a duplicate local notification.
    $dataString['title'] = '';
    $dataString['body'] = '';

    $message = [
        'token' => $token,

        'notification' => [
            'title' => $title,
            'body' => $body,
        ],

        'data' => $dataString,

        'android' => [
            'priority' => 'high',
            'notification' => [
                'channel_id' => 'orders_channel',
                'sound' => 'default',
            ],
        ],

        'apns' => [
            'headers' => [
                'apns-priority' => '10',
                'apns-push-type' => 'alert',
            ],
            'payload' => [
                'aps' => [
                    'badge' => $badge,
                    'sound' => 'default',
                ],
            ],
        ],
    ];

    $response = $client->post(
        "https://fcm.googleapis.com/v1/projects/{$this->projectId}/messages:send",
        [
            'headers' => [
                'Authorization' => 'Bearer ' . $accessToken,
                'Content-Type' => 'application/json',
            ],
            'json' => ['message' => $message],
        ]
    );

    return json_decode($response->getBody(), true);
}
    /**
     * Client-specific notification sender.
     * Kept separate from delivery notification flow for clearer ownership.
     */
public function sendClientNotification(string $token, string $title, string $body, array $data = [])
{
    $client = new GuzzleClient();
    $accessToken = $this->getAccessToken();

    $dataString = $this->stringifyData($data);

    $badge = isset($data['badge']) ? (int) $data['badge'] : 1;

    $imageUrl = $data['image_url'] ?? $data['image'] ?? null;
    $imageUrl = is_string($imageUrl) ? trim($imageUrl) : null;
    $imageUrl = $imageUrl !== '' ? $imageUrl : null;

    // Keep title/body only in the FCM notification block.
    // Installed Flutter app creates a local notification from data.title/body
    // in background, so empty strings prevent duplicate notifications.
    $dataString['title'] = '';
    $dataString['body'] = '';

    if ($imageUrl) {
        $dataString['image_url'] = $imageUrl;
        $dataString['image'] = $imageUrl;
    }

    $message = [
        'token' => $token,
        'notification' => [
            'title' => $title,
            'body' => $body,
        ],
        'data' => $dataString,
        'android' => [
            'priority' => 'high',
            'notification' => [
                'channel_id' => 'orders_channel',
                'sound' => 'default',
            ],
        ],
        'apns' => [
            'headers' => [
                'apns-priority' => '10',
                'apns-push-type' => 'alert',
            ],
            'payload' => [
                'aps' => [
                    'badge' => $badge,
                    'sound' => 'default',
                    'mutable-content' => 1,
                ],
            ],
        ],
    ];

    if ($imageUrl) {
        $message['android']['notification']['image'] = $imageUrl;

        $message['apns']['fcm_options'] = [
            'image' => $imageUrl,
        ];
    }

    try {
        $response = $client->post(
            "https://fcm.googleapis.com/v1/projects/{$this->projectId}/messages:send",
            [
                'headers' => [
                    'Authorization' => 'Bearer ' . $accessToken,
                    'Content-Type' => 'application/json',
                ],
                'json' => ['message' => $message],
            ]
        );

        return json_decode($response->getBody(), true);
    } catch (Throwable $e) {
        $context = $this->extractHttpErrorContext($e);

        \Log::error('FCM client notification request failed', [
            'project_id' => $this->projectId,
            'token_prefix' => substr($token, 0, 20) . '***',
            'title' => $title,
            'body_preview' => mb_substr($body, 0, 120),
            'http_status' => $context['status_code'],
            'fcm_error_status' => $context['fcm_error_status'],
            'fcm_error_code' => $context['fcm_error_code'],
            'fcm_error_message' => $context['fcm_error_message'],
            'response_body' => $context['response_body'],
            'exception' => $e->getMessage(),
        ]);

        throw $e;
    }
}
    private function extractHttpErrorContext(Throwable $e): array
    {
        $statusCode = null;
        $responseBody = null;
        $fcmErrorStatus = null;
        $fcmErrorCode = null;
        $fcmErrorMessage = null;

        if ($e instanceof RequestException && $e->hasResponse()) {
            $response = $e->getResponse();
            $statusCode = $response->getStatusCode();
            $responseBody = (string) $response->getBody();

            $decoded = json_decode($responseBody, true);
            if (is_array($decoded)) {
                $fcmErrorStatus = $decoded['error']['status'] ?? null;
                $fcmErrorCode = $decoded['error']['code'] ?? null;
                $fcmErrorMessage = $decoded['error']['message'] ?? null;
            }
        }

        return [
            'status_code' => $statusCode,
            'response_body' => $responseBody,
            'fcm_error_status' => $fcmErrorStatus,
            'fcm_error_code' => $fcmErrorCode,
            'fcm_error_message' => $fcmErrorMessage,
        ];
    }

    public function sendNotificationToMultiple(
        array $tokens,
        string $title,
        string $body,
        array $data = []
    ): void {
        $tokens = array_values(array_unique(array_filter($tokens)));

        foreach ($tokens as $token) {
            try {
                $this->sendNotification($token, $title, $body, $data);
            } catch (\Exception $e) {
                \Log::error('FCM error for token ' . $token . ': ' . $e->getMessage());
            }
        }
    }

    /**
     * Client-specific multi-send helper.
     * Kept separate from delivery notification flow for clearer ownership.
     */
    public function sendClientNotificationToMultiple(
        array $tokens,
        string $title,
        string $body,
        array $data = []
    ): void {
        $tokens = array_values(array_unique(array_filter($tokens)));

        foreach ($tokens as $token) {
            try {
                $this->sendClientNotification($token, $title, $body, $data);
            } catch (\Exception $e) {
                \Log::error('FCM client notification error for token ' . $token . ': ' . $e->getMessage());
            }
        }
    }

    private function getAccessToken(): string
    {
        $client = new GoogleClient();
        $client->setAuthConfig($this->credentialsPath);
        $client->addScope([
            'https://www.googleapis.com/auth/firebase.messaging',
            'https://www.googleapis.com/auth/firebase.database',
            'https://www.googleapis.com/auth/userinfo.email',
        ]);
        $client->refreshTokenWithAssertion();

        $token = $client->getAccessToken();

        return $token['access_token'];
    }

    public function isInvalidTokenError(string $errorMessage): bool
    {
        $indicators = [
            'UNREGISTERED',
            'SENDER_ID_MISMATCH',
            'SenderId mismatch',
            'registration-token-not-registered',
            'NotRegistered',
            'InvalidRegistration',
            'Invalid registration token',
            'NOT_FOUND',
            'Token has expired',
            'INVALID_ARGUMENT',
        ];

        foreach ($indicators as $indicator) {
            if (str_contains($errorMessage, $indicator)) {
                return true;
            }
        }

        return false;
    }

    public function isAuthConfigError(string $errorMessage): bool
    {
        if ($this->isApnsAuthError($errorMessage)) {
            return false;
        }

        $indicators = [
            'Unauthenticated',
            'UNAUTHENTICATED',
            'Unauthorized',
            'OAuth 2',
            'authentication credential',
            'invalid_grant',
            'Could not load the default credentials',
            'Unable to fetch a fresh access token',
        ];

        if (preg_match('/\b401\b/', $errorMessage) && !$this->isInvalidTokenError($errorMessage)) {
            return true;
        }

        foreach ($indicators as $indicator) {
            if (str_contains($errorMessage, $indicator)) {
                return true;
            }
        }

        return false;
    }

    public function isApnsAuthError(string $errorMessage): bool
    {
        $indicators = [
            'Auth error from APNS or Web Push Service',
            'THIRD_PARTY_AUTH_ERROR',
            'APNS',
            'Web Push Service',
        ];

        foreach ($indicators as $indicator) {
            if (str_contains($errorMessage, $indicator)) {
                return true;
            }
        }

        return false;
    }

    public function isSenderIdMismatch(string $errorMessage): bool
    {
        return str_contains($errorMessage, 'SENDER_ID_MISMATCH') ||
            str_contains($errorMessage, 'SenderId mismatch');
    }

    public function testConnection(): array
    {
        $checks = [
            'credentials_file_exists' => false,
            'credentials_json_valid' => false,
            'credentials_has_fields' => false,
            'access_token_obtained' => false,
            'database_url_configured' => !empty($this->databaseUrl),
        ];

        if (!file_exists($this->credentialsPath)) {
            return [
                'success' => false,
                'project_id' => $this->projectId,
                'error' => 'Service account file not found at: ' . $this->credentialsPath,
                'checks' => $checks,
            ];
        }

        $checks['credentials_file_exists'] = true;

        $json = json_decode(file_get_contents($this->credentialsPath), true);

        if (json_last_error() !== JSON_ERROR_NONE || !is_array($json)) {
            return [
                'success' => false,
                'project_id' => $this->projectId,
                'error' => 'Service account file is not valid JSON.',
                'checks' => $checks,
            ];
        }

        $checks['credentials_json_valid'] = true;

        $requiredFields = ['type', 'project_id', 'private_key', 'client_email'];
        $missingFields = array_diff($requiredFields, array_keys($json));

        if (!empty($missingFields)) {
            return [
                'success' => false,
                'project_id' => $this->projectId,
                'error' => 'Service account file missing fields: ' . implode(', ', $missingFields),
                'checks' => $checks,
            ];
        }

        $checks['credentials_has_fields'] = true;

        try {
            $accessToken = $this->getAccessToken();
            $checks['access_token_obtained'] = !empty($accessToken);

            return [
                'success' => true,
                'project_id' => $this->projectId,
                'database_url' => $this->databaseUrl,
                'service_account' => $json['client_email'],
                'error' => null,
                'checks' => $checks,
            ];
        } catch (\Exception $e) {
            return [
                'success' => false,
                'project_id' => $this->projectId,
                'database_url' => $this->databaseUrl,
                'error' => 'Failed to obtain access token: ' . $e->getMessage(),
                'checks' => $checks,
            ];
        }
    }
}