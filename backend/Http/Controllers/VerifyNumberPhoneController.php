<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\User;
use App\Models\PhoneVerification;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Validator;

class VerifyNumberPhoneController extends Controller
{

public function verifyFirebaseToken(Request $request)
{
    // 1. Validation
    $validator = Validator::make($request->all(), [
        'firebase_uid' => 'required|string',
        'purpose' => 'required|string|in:registration,change_phone,forgot_password',
        'phone' => 'required|string',
        'user_id' => 'nullable|integer|exists:users,id',
        'old_phone' => 'nullable|string',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    DB::beginTransaction();

    try {
        $phone = $request->phone;
        $purpose = $request->purpose;
        $firebaseUid = $request->firebase_uid;

        // Handle different purposes
        switch ($purpose) {

            case 'registration':
                // Find user by firebase_uid
                $user = User::where('firebase_uid', $firebaseUid)->first();

                if (!$user) {
                    return response()->json([
                        'success' => false,
                        'error_key' => 'api.error_user_not_found',
                    ], 404);
                }

                // Verify phone matches
                if ($user->number_phone !== $phone) {
                    return response()->json([
                        'success' => false,
                        'error_key' => 'api.error_phone_mismatch',
                    ], 400);
                }

                // Update verification status
                $user->number_phone_verified_at = now();
                $user->status = in_array($user->role_id, [1, 4, 5])
                    ? 'approved'
                    : 'pending';

                $messageKey = $user->role_id == 3
                    ? 'api.success_phone_verified_driver_pending'
                    : 'api.success_phone_verified_successfully';
                break;

            case 'change_phone':
                if (!$request->user_id) {
                    return response()->json([
                        'success' => false,
                        'error_key' => 'api.error_user_id_required',
                    ], 400);
                }

                $user = User::find($request->user_id);

                if (!$user) {
                    return response()->json([
                        'success' => false,
                        'error_key' => 'api.error_user_not_found',
                    ], 404);
                }

                // ✅ UPDATE firebase_uid instead of rejecting (user is already authenticated via JWT)
                if ($user->firebase_uid !== $firebaseUid) {
                    $user->firebase_uid = $firebaseUid;
                }

                $oldStatus = $user->status;

                // Update to new phone
                $user->number_phone = $phone;
                $user->number_phone_verified_at = now();

                if ($oldStatus === 'approved') {
                    $user->status = 'approved';
                } elseif ($oldStatus === 'unverified' && $user->role_id == 3) {
                    $user->status = 'pending';
                } else {
                    $user->status = 'approved';
                }

                $messageKey = 'api.success_phone_changed_successfully';
                break;

            case 'forgot_password':
                // Find user by phone
                $user = User::where('number_phone', $phone)
                    ->whereIn('status', ['approved', 'banned', 'pending'])
                    ->first();

                if (!$user) {
                    return response()->json([
                        'success' => false,
                        'error_key' => 'api.error_user_not_found',
                    ], 404);
                }

                // Update firebase_uid if it changed
                if ($user->firebase_uid !== $firebaseUid) {
                    $user->firebase_uid = $firebaseUid;
                }

                $user->number_phone_verified_at = now();
                $messageKey = 'api.success_phone_verified_for_password_reset';
                break;

            default:
                return response()->json([
                    'success' => false,
                    'error_key' => 'api.error_invalid_verification_purpose',
                ], 400);
        }

        // Save changes
        $user->save();

        DB::commit();

        return response()->json([
            'success' => true,
            'message_key' => $messageKey,
            'user_id' => $user->id,
            'data' => [
                'user' => [
                    'id' => $user->id,
                    'name' => $user->name,
                    'number_phone' => $user->number_phone,
                    'status' => $user->status,
                    'role_id' => $user->role_id,
                ]
            ]
        ]);

    } catch (\Exception $e) {
        DB::rollBack();

        return response()->json([
            'success' => false,
            'error_key' => 'api.error_phone_verification_failed',
            'error' => $e->getMessage(),
        ], 500);
    }
}


private function convertToErrorKey(string $message): string
{
    $msg = strtolower($message);

    /* ================= Validation: required ================= */
    if (str_contains($msg, 'required')) {
        if (str_contains($msg, 'firebase_uid')) return 'api.error_firebase_uid_required';
        if (str_contains($msg, 'purpose')) return 'api.error_purpose_required';
        if (str_contains($msg, 'phone')) return 'api.error_phone_required';
        if (str_contains($msg, 'user_id')) return 'api.error_user_id_required';
        // Only keep fields that exist in this controller's validation
    }

    /* ================= Validation: exists ================= */
    if (str_contains($msg, 'exists')) {
        if (str_contains($msg, 'user')) return 'api.error_user_not_found';
    }

    /* ================= Validation: in ================= */
    if (str_contains($msg, 'in:')) {
        if (str_contains($msg, 'purpose')) return 'api.error_invalid_purpose';
    }

    /* ================= Validation: string ================= */
    if (str_contains($msg, 'string')) {
        if (str_contains($msg, 'firebase_uid')) return 'api.error_firebase_uid_invalid';
        if (str_contains($msg, 'purpose')) return 'api.error_purpose_invalid';
        if (str_contains($msg, 'phone')) return 'api.error_phone_invalid';
        if (str_contains($msg, 'old_phone')) return 'api.error_old_phone_invalid';
    }

    /* ================= Validation: integer ================= */
    if (str_contains($msg, 'integer')) {
        if (str_contains($msg, 'user_id')) return 'api.error_user_id_invalid';
    }

    /* ================= Fallback ================= */
    return 'api.error_validation_failed';
}

}