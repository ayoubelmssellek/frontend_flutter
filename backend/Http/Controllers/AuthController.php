<?php

namespace App\Http\Controllers;

use App\Models\User;
use App\Models\Client;
use App\Models\Delivery_Driver;
use App\Models\Business_Owner;
use App\Models\PhoneVerification;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Mail;
use PHPOpenSourceSaver\JWTAuth\Facades\JWTAuth;
use Twilio\Rest\Client as TwilioClient;
use App\Services\TwilioService;
use App\Models\Business_Type;
use App\Models\Admin;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Validator; 



class AuthController extends Controller
{
    
public function checkPhone(Request $request)
{
    // 1. Validation
    $validator = Validator::make($request->all(), [
        'number_phone' => 'required|string',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError); 

        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    $number = $request->number_phone;

    // 2. التحقق من الرقم مع استثناء deleted/pending_deletion
    $existingUser = User::where('number_phone', $number)
        ->whereIn('status', ['approved', 'active', 'banned', 'pending']) // الحسابات النشطة
        ->first();

    if ($existingUser) {
        return response()->json([
            'exists' => true,
            'message' => 'api.phone_exists', // الحساب موجود ونشط
        ]);
    }

    // إذا الرقم موجود فقط في deleted / pending_deletion → يمكن إعادة التسجيل
    return response()->json([
        'exists' => false,
        'message' => 'api.phone_available', // ✅ الرقم متاح لإعادة التسجيل
    ]);
}


public function client_register(Request $request)
{
    // 1. Validation (بدون unique على number_phone)
    $validator = Validator::make($request->all(), [
        'name' => 'required|string',
        'number_phone' => 'required|string', // ❌ ما عادش unique هنا
        'password' => 'required|string|min:8|confirmed',
        'email' => 'nullable|email|max:255',
        'firebase_uid' => 'required|string',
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
        // 2. تحقق من firebase_uid مسبقاً
        $existingUser = User::where('firebase_uid', $request->firebase_uid)->first();
        if ($existingUser) {
            return response()->json([
                'success' => false,
                'message' => 'api.firebase_uid_exists'
            ], 400);
        }

        // 3. تحقق من number_phone مع استثناء deleted/pending_deletion
        $existingPhone = User::where('number_phone', $request->number_phone)
            ->whereIn('status', ['approved', 'banned'])
            ->first();

        if ($existingPhone) {
            return response()->json([
                'success' => false,
                'message' => 'api.number_phone_exists'
            ], 400);
        }

        // 4. إنشاء المستخدم
        $user = User::create([
            'name' => $request->name,
            'number_phone' => $request->number_phone,
            'password' => Hash::make($request->password),
            'firebase_uid' => $request->firebase_uid,
            'role_id' => 1,
            'status' => 'approved',
            'number_phone_verified_at' => now(),
            'email' => $request->email,
        ]);

        Client::create(['user_id' => $user->id]);

        DB::commit();

        // تسجيل الدخول تلقائياً
        $credentials = [
            'number_phone' => $request->number_phone,
            'password' => $request->password
        ];

        if (!$token = auth()->attempt($credentials)) {
            return response()->json([
                'success' => false,
                'message' => 'api.invalid_credentials'
            ], 401);
        }

        $authUser = auth()->user();
        $authUser->load('role');

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_client_registered_successfully',
            'user' => [
                'id' => $authUser->id,
                'name' => $authUser->name,
                'number_phone' => $authUser->number_phone,
                'email' => $authUser->email,
                'number_phone_verified_at' => $authUser->number_phone_verified_at,
                'firebase_uid' => $authUser->firebase_uid,
                'status' => $authUser->status,
                'role_id' => $authUser->role_id,
                'created_at' => $authUser->created_at,
                'updated_at' => $authUser->updated_at,
                'role_name' => $authUser->role->role_name ?? 'client',
                'client_id' => $authUser->client->id ?? null,
            ],
            'token' => $token
        ], 200);

    } catch (\Exception $e) {
    DB::rollBack();

    return response()->json([
        'success' => false,
        'message' => 'api.registration_failed',
        'error' => $e->getMessage(), // الخطأ الحقيقي
    ], 500);
    }
}



public function delivery_driver_register(Request $request)
{
    // 1. Validation (بدون unique على number_phone)
    $validator = Validator::make($request->all(), [
        'name' => 'required|string|max:255',
        'number_phone' => 'required|string', // ❌ ما عادش unique هنا
        'password' => 'required|min:8|confirmed',
        'firebase_uid' => 'required|string',
        'avatar' => 'nullable|image|max:2048',
        'email' => 'nullable|email|max:255',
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

    $tempPath = null;
    if ($request->hasFile('avatar')) {
        $file = $request->file('avatar');
        $tempPath = 'avatars/' . uniqid() . '.' . $file->getClientOriginalExtension();
        $stored = Storage::disk('public')->put($tempPath, file_get_contents($file));
        if (!$stored) {
            return response()->json([
                'success' => false,
                'message' => 'api.avatar_upload_failed'
            ], 500);
        }
    }

    try {
        // تحقق من Firebase UID مسبقاً
        $existingUser = User::where('firebase_uid', $request->firebase_uid)->first();
        if ($existingUser) {
            if ($tempPath && Storage::disk('public')->exists($tempPath)) {
                Storage::disk('public')->delete($tempPath);
            }
            return response()->json([
                'success' => false,
                'message' => 'api.account_already_registered'
            ], 400);
        }

        // تحقق من number_phone مع استثناء deleted/pending_deletion
        $existingPhone = User::where('number_phone', $request->number_phone)
            ->whereIn('status', ['approved', 'banned', 'pending'])
            ->first();

        if ($existingPhone) {
            return response()->json([
                'success' => false,
                'message' => 'api.number_phone_exists'
            ], 400);
        }

        // إنشاء المستخدم
        $user = User::create([
            'name' => $validator->validated()['name'],
            'number_phone' => $validator->validated()['number_phone'],
            'email' => $validator->validated()['email'] ?? null,
            'password' => Hash::make($validator->validated()['password']),
            'firebase_uid' => $request->firebase_uid,
            'role_id' => 3,
            'status' => 'pending', // كما كان
            'number_phone_verified_at' => now(),
        ]);

        Delivery_Driver::create([
            'user_id' => $user->id,
            'avatar' => $tempPath,
            'is_active' => false,
            'avg_rating' => 0.0,
        ]);

        DB::commit();

        // تسجيل الدخول تلقائياً
        $credentials = [
            'number_phone' => $request->number_phone,
            'password' => $validator->validated()['password']
        ];

        if (!$token = auth()->attempt($credentials)) {
            return response()->json([
                'success' => false,
                'message' => 'api.invalid_credentials'
            ], 401);
        }

        // جلب المستخدم مع العلاقات
        $authUser = auth()->user();
        $authUser->load('role', 'deliveryDriver');

        return response()->json([
            'success' => true,
            'message_key' => 'api.success_driver_registered_successfully',
            'user' => [
                'id' => $authUser->id,
                'name' => $authUser->name,
                'number_phone' => $authUser->number_phone,
                'number_phone_verified_at' => $authUser->number_phone_verified_at,
                'firebase_uid' => $authUser->firebase_uid,
                'status' => $authUser->status,
                'role_id' => $authUser->role_id,
                'created_at' => $authUser->created_at,
                'updated_at' => $authUser->updated_at,
                'email' => $authUser->email,
                'role_name' => $authUser->role->role_name ?? 'delivery_driver',
                'delivery_driver_id' => $authUser->deliveryDriver->id ?? null,
            ],
            'token' => $token,
        ], 200);

    } catch (\Exception $e) {
        DB::rollBack();
        if ($tempPath && Storage::disk('public')->exists($tempPath)) {
            Storage::disk('public')->delete($tempPath);
        }

        return response()->json([
            'success' => false,
            'message' => 'api.registration_failed',
            'error' => $e->getMessage(),
        ], 500);
    }
}



 

public function login(Request $request)
{
    // 1. Validation
    $validator = Validator::make($request->all(), [
        'number_phone' => 'required|exists:users,number_phone',
        'password' => 'required',
    ]);

    if ($validator->fails()) {
        $firstError = strtolower($validator->errors()->first());
        $errorKey = $this->convertToErrorKey($firstError);
        
        return response()->json([
            'success' => false,
            'error_key' => $errorKey,
        ], 422);
    }

    // 2. Authentication
    $credentials = $validator->validated();
    
    if (!$token = auth()->attempt($credentials)) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_invalid_credentials',
        ], 401);
    }

    // 3. Check user status
    $user = auth()->user();
    $user->load('role');

    if (in_array($user->status, ['pending_deletion', 'deleted'])) {
        auth()->logout(); // منع الاستخدام
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_invalid_credentials',
        ], 403);
    }

    // 4. Success response
    return response()->json([
        'success' => true,
        'message_key' => 'api.success_login',
        'user' => [
            'id' => $user->id,
            'name' => $user->name,
            'number_phone' => $user->number_phone,
            'email' => $user->email,
            'role_id' => $user->role->id,
            'role_name' => $user->role->role_name,
            'status' => $user->status,
        ],
        'token' => $token,
    ]);
}
/**
/**
 * تحويل رسائل Validation و Errors الإنجليزية إلى error_key
 */
/**
 * تحويل رسائل Validation و Errors الإنجليزية إلى error_key
 */
private function convertToErrorKey(string $message): string
{
    $msg = strtolower($message);

    /* ================= Validation errors ================= */

    // Required
    if (str_contains($msg, 'required')) {
        if (str_contains($msg, 'phone')) {
            return 'api.phone_required'; // checkPhone, login, client_register, driver_register, forgotPassword, changeNumberPhone
        }
        if (str_contains($msg, 'new_number_phone')) {
            return 'api.new_phone_required'; // changeNumberPhone
        }
        if (str_contains($msg, 'fcm_token')) {
            return 'api.fcm_required'; // updateFcmToken
        }
        if (str_contains($msg, 'password')) {
            return 'api.password_required'; // login, client_register, driver_register, resetPassword, updatePassword
        }
        if (str_contains($msg, 'current_password')) {
            return 'api.current_password_required'; // updatePassword
        }
        if (str_contains($msg, 'new_password')) {
            return 'api.new_password_required'; // resetPassword, updatePassword
        }
        if (str_contains($msg, 'name')) {
            return 'api.name_required'; // client_register, driver_register, updateProfile
        }
        if (str_contains($msg, 'firebase')) {
            return 'api.firebase_uid_required'; // client_register, driver_register
        }
        if (str_contains($msg, 'avatar')) {
            return 'api.avatar_required'; // driver_register, updateProfile
        }
        if (str_contains($msg, 'user_id')) {
            return 'api.user_id_required'; // resetPassword
        }
    }

    // Unique
    if (str_contains($msg, 'unique')) {
        if (str_contains($msg, 'phone')) {
            return 'api.error_phone_already_taken'; // client_register, driver_register
        }
    }

    // Exists
    if (str_contains($msg, 'exists')) {
        if (str_contains($msg, 'phone')) {
            return 'api.error_phone_not_found'; // login, checkPhone, forgotPassword
        }
        if (str_contains($msg, 'user_id')) {
            return 'api.error_user_not_found'; // resetPassword
        }
    }

    // Min / Max / Length
    if (str_contains($msg, 'at least') || str_contains($msg, 'minimum')) {
        if (str_contains($msg, 'password')) {
            return 'api.error_password_min'; // client_register, driver_register, resetPassword, updatePassword
        }
    }

    if (str_contains($msg, 'maximum') || str_contains($msg, 'max')) {
        if (str_contains($msg, 'name')) {
            return 'api.error_name_max'; // driver_register, updateProfile
        }
        if (str_contains($msg, 'avatar')) {
            return 'api.avatar_max'; // driver_register, updateProfile
        }
    }

    // Confirmed
    if (str_contains($msg, 'confirmation')) {
        if (str_contains($msg, 'password')) {
            return 'api.password_confirmation'; // client_register, driver_register, resetPassword, updatePassword
        }
    }

    // Image validation
    if (str_contains($msg, 'image')) {
        if (str_contains($msg, 'avatar')) {
            return 'api.error_avatar_invalid'; // driver_register, updateProfile
        }
    }

    /* ================= Authentication errors ================= */
    if (str_contains($msg, 'credentials') || str_contains($msg, 'login') || str_contains($msg, 'invalid')) {
        return 'api.error_invalid_credentials'; // login, updatePassword (wrong current password)
    }

    /* ================= Fallback / Other ================= */
    return 'api.error'; // أي خطأ آخر
}






  public function me(Request $request)
  {
      $user = auth()->user();

    if (!$user) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_unauthenticated',
        ], 401);
    }

      // نجلب دور المستخدم والعلاقة الخاصة به فقط
      switch ($user->role_id) {
          case 1: // client
              $user->load('role', 'client');
              break;
          case 2: // business owner
              $user->load('role', 'businessOwner');
              break;
          case 3: // delivery driver
              $user->load('role', 'deliveryDriver');
              break;
          case 4: // admin
             $user->load('role', 'admin','deliveryDriver');
              break;
          case 5: // super_admin
              $user->load('role', 'admin');
              break;
          default:
              $user->load('role');
      }

      $result = $user->toArray();
      $result['role_name'] = $user->role->role_name;
      unset($result['role']);

      // أضف فقط الـ relation المناسب كـ id
      if ($user->role_id == 1 && $user->client) {
          $result['client_id'] = $user->client->id;
      } elseif ($user->role_id == 2 && $user->businessOwner) {
          $result['business_owner_id'] = $user->businessOwner->id;
      } elseif ($user->role_id == 3  && $user->deliveryDriver) {
          $result['delivery_driver_id'] = $user->deliveryDriver->id;
      } elseif (($user->role_id == 4 || $user->role_id == 5) && $user->admin) {
          $result['admin_id'] = $user->admin->id ;
      }

      // إزالة العلاقات الغير لازمة
      unset($result['client'], $result['businessOwner'], $result['deliveryDriver'], $result['admin']);

      return $result;
  }

  public function logout(Request $request)
  {
      try {
          $user = auth()->user();
  
          if ($user) {
              switch ($user->role_id) {
                  case 1: // client
                      Client::where('user_id', $user->id)
                          ->update(['fcm_token' => null]);
                      break;
  
                  case 2: // business owner
                      Business_Owner::where('user_id', $user->id)
                          ->update(['fcm_token' => null]);
                      break;
  
                  case 3:
                  case 4:    // delivery driver
                      Delivery_Driver::where('user_id', $user->id)
                          ->update(['fcm_token' => null]);
                      break;
              }
          }
  
          JWTAuth::invalidate(JWTAuth::getToken());
  
          return response()->json([
              'success' => true,
              'message_key' => 'api.success_logout',
          ]);
  
      } catch (\Exception $e) {
  
          return response()->json([
              'success' => false,
              'error_key' => 'api.logout_failed',
          ], 500);
      }
  }


//   public function forgotPassword(Request $request, TwilioService $twilio)
//   {
//       // 1️⃣ Validation بدون exists
//       $validator = Validator::make($request->all(), [
//           'number_phone' => 'required|string',
//       ]);

//       if ($validator->fails()) {
//           $firstError = strtolower($validator->errors()->first());
//           $errorKey = $this->convertToErrorKey($firstError);

//           return response()->json([
//               'success' => false,
//               'error_key' => $errorKey,
//           ], 422);
//       }

//       $number = $request->number_phone;

//       // 2️⃣ البحث عن المستخدم مع تجاهل الحسابات المحذوفة أو المعلقة للحذف
//       $user = User::where('number_phone', $number)
//           ->whereIn('status', ['approved', 'banned', 'pending'])
//           ->first();

//       if (!$user) {
//           return response()->json([
//               'success' => false,
//               'error_key' => 'api.error_user_not_found',
//           ], 404);
//       }

//       DB::beginTransaction();

//       try {
//           // توليد كود التحقق
//           $code = rand(1000, 9999);

//           // تجهيز رقم الهاتف
//           $phoneNumber = $number;
//           if (str_starts_with($phoneNumber, '0')) {
//               $phoneNumber = '+212' . substr($phoneNumber, 1);
//           }
//           if (!str_starts_with($phoneNumber, '+')) {
//               $phoneNumber = '+212' . $phoneNumber;
//           }

//           // إرسال WhatsApp
//           $whatsappStatus = 'success';
//           try {
//               $twilio->sendWhatsApp($phoneNumber, "Your password reset code is: $code");
//           } catch (\Exception $e) {
//               $whatsappStatus = 'failed';
//           }

//           // حفظ كود التحقق
//           PhoneVerification::updateOrCreate(
//               [
//                   'user_id' => $user->id,
//                   'purpose' => 'forgot_password',
//               ],
//               [
//                   'number_phone' => $number,
//                   'verification_code' => $code,
//                   'expires_at' => now()->addMinutes(15),
//               ]
//           );

//           DB::commit();

//           return response()->json([
//               'success' => true,
//               'message_key' => $whatsappStatus === 'failed'
//                   ? 'auth.success.forgot_password_whatsapp_failed'
//                   : 'auth.success.forgot_password_sent',
//               'whatsapp_status' => $whatsappStatus,
//               'user_id' => $user->id,
//           ]);

//       } catch (\Exception $e) {
//           DB::rollBack();

//           return response()->json([
//               'success' => false,
//               'error_key' => 'api.error_forgot_password_failed',
//           ], 500);
//       }
//   }






    // public function resetPassword(Request $request)
    // {
    //     // Validation بالـ keys
    //     $validator = Validator::make($request->all(), [
    //         'user_id' => 'required|exists:users,id',
    //         'new_password' => 'required|string|min:6|confirmed',
    //     ]);
    
    //     if ($validator->fails()) {
    //         $firstError = strtolower($validator->errors()->first());
    //         $errorKey = $this->convertToErrorKey($firstError);
    
    //         return response()->json([
    //             'success' => false,
    //             'error_key' => $errorKey,
    //         ], 422);
    //     }
    
    //     try {
    //         $user = User::findOrFail($request->user_id);
    //         $user->password = Hash::make($request->new_password);
    //         $user->save();
    
    //         return response()->json([
    //             'success' => true,
    //             'message_key' => 'api.success_password_reset',
    //         ]);
    
    //     } catch (\Exception $e) {
    

    //         return response()->json([
    //             'success' => false,
    //             'error_key' => 'api.error_password_reset_failed',
    //         ], 500);
    //     }
    // }



    public function updateProfile(Request $request)
    {
        $user = auth()->user();
    
        if (!$user) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.error_unauthenticated',
            ], 401);
        }
    
        // Validation بالـ keys
        $validator = Validator::make($request->all(), [
            'name' => 'sometimes|required|string|max:255',
            'avatar' => 'sometimes|image|max:2048|mimes:jpg,png,jpeg,webp',
            'email' => 'nullable|email|max:255',
        ]);
    
        if ($validator->fails()) {
            $firstError = strtolower($validator->errors()->first());
            $errorKey = $this->convertToErrorKey($firstError);
    
            return response()->json([
                'success' => false,
                'error_key' => $errorKey,
            ], 422);
        }
    
        try {
    
            if ($request->has('name')) {
                $user->name = $request->name;
            }
            if ($request->has('email')) {
                $user->email = $request->email;
            }
    
            if ($request->hasFile('avatar')) {
    
                // حذف الصورة القديمة إن وجدت
                if (
                    $user->deliveryDriver &&
                    $user->deliveryDriver->avatar
                ) {
                    Storage::disk('public')
                        ->delete($user->deliveryDriver->avatar);
                }
    
                $avatarPath = $request
                    ->file('avatar')
                    ->store('avatars', 'public');
    
                if ($user->deliveryDriver) {
                    $user->deliveryDriver->avatar = $avatarPath;
                    $user->deliveryDriver->save();
                }
            }
    
            $user->save();
    
            return response()->json([
                'success' => true,
                'message_key' => 'api.success_profile_successfully_updated',
                'data' => $user,
            ]);
    
        } catch (\Exception $e) {
    

            return response()->json([
                'success' => false,
                'error_key' => 'api.error_profile_update_failed',
            ], 500);
        }
    }


    public function updatePassword(Request $request)
    {
        $user = auth()->user();
    
        if (!$user) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.error_unauthenticated',
            ], 401);
        }
    
        // Validation بالـ keys
        $validator = Validator::make($request->all(), [
            'current_password' => 'required|string',
            'new_password' => 'required|string|min:8|confirmed',
        ]);
    
        if ($validator->fails()) {
            $firstError = strtolower($validator->errors()->first());
            $errorKey = $this->convertToErrorKey($firstError);
    
            return response()->json([
                'success' => false,
                'error_key' => $errorKey,
            ], 422);
        }
    
        // التحقق من كلمة المرور الحالية
        if (!Hash::check($request->current_password, $user->password)) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.error_current_password_invalid',
            ], 400);
        }
    
        try {
            $user->password = Hash::make($request->new_password);
            $user->save();
    
            return response()->json([
                'success' => true,
                'message_key' => 'api.success_password_updated',
            ]);
    
        } catch (\Exception $e) {
    

            return response()->json([
                'success' => false,
                'error_key' => 'api.error_password_update_failed',
            ], 500);
        }
    }


    // public function changeNumberPhone(Request $request, TwilioService $twilio)
    // {
    //     $user = auth()->user();
    
    //     if (!$user) {
    //         return response()->json([
    //             'success' => false,
    //             'error_key' => 'api.error_unauthenticated',
    //         ], 401);
    //     }
    
    //     // Validation بالـ keys
    //     $validator = Validator::make($request->all(), [
    //         'new_number_phone' => 'required|string',
    //     ]);
    
    //     if ($validator->fails()) {
    //         $firstError = strtolower($validator->errors()->first());
    //         $errorKey = $this->convertToErrorKey($firstError);
    
    //         return response()->json([
    //             'success' => false,
    //             'error_key' => $errorKey,
    //         ], 422);
    //     }
    
    //     $oldNumber = $user->number_phone;
    
    //     if (
    //         $oldNumber === $request->new_number_phone &&
    //         $user->status === 'approved'
    //     ) {
    //         return response()->json([
    //             'success' => false,
    //             'error_key' => 'api.error_same_number_phone',
    //         ], 400);
    //     }
    
    //     DB::beginTransaction();
    
    //     try {
    
    //         // إنشاء كود التحقق
    //         $code = rand(1000, 9999);
    
    //         PhoneVerification::create([
    //             'user_id' => $user->id,
    //             'number_phone' => $request->new_number_phone,
    //             'verification_code' => $code,
    //             'purpose' => 'change_number_phone',
    //             'expires_at' => now()->addMinutes(15),
    //         ]);
    
    //         DB::commit();
    
    //         $whatsappStatus = 'success';
    
    //         // تجهيز الرقم
    //         $phoneNumber = $request->new_number_phone;
    
    //         if (str_starts_with($phoneNumber, '0')) {
    //             $phoneNumber = '+212' . substr($phoneNumber, 1);
    //         }
    
    //         if (!str_starts_with($phoneNumber, '+')) {
    //             $phoneNumber = '+212' . $phoneNumber;
    //         }
    
    //         // إرسال واتساب (لا يوقف العملية)
    //         try {
    //             $twilio->sendWhatsApp(
    //                 $phoneNumber,
    //                 "Your phone verification code is: $code"
    //             );
    
    //             $user->status = 'unverified';
    //             $user->number_phone_verified_at = null;
    //             $user->save();
    
    //             return response()->json([
    //                 'success' => true,
    //                 'message_key' => 'api.phone_verification_sent',
    //                 'whatsapp_status' => $whatsappStatus,
    //             ]);
    
    //         } catch (\Exception $e) {
    

    //             $whatsappStatus = 'failed';
    
    //             // اعتماد الرقم مباشرة
    //             $user->number_phone = $request->new_number_phone;
    //             $user->number_phone_verified_at = now();
    //             $user->status = 'approved';
    //             $user->save();
    
    //             return response()->json([
    //                 'success' => true,
    //                 'message_key' => 'api.phone_verified_directly',
    //                 'whatsapp_status' => $whatsappStatus,
    //             ]);
    //         }
    
    //     } catch (\Exception $e) {
    
    //         DB::rollBack();

    //         return response()->json([
    //             'success' => false,
    //             'error_key' => 'api.phone_verification_failed',
    //         ], 500);
    //     }
    // }





    public function updateFcmToken(Request $request)
    {
        $user = auth()->user();
    
        if (!$user) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.unauthenticated',
            ], 401);
        }
    
        // Validation with FCM token format check
        $validator = Validator::make($request->all(), [
            'fcm_token' => 'required|string|min:20',  // FCM tokens are typically 150+ chars but at least 20
        ]);
    
        if ($validator->fails()) {
            $firstError = strtolower($validator->errors()->first());
            $errorKey = $this->convertToErrorKey($firstError);
    
            return response()->json([
                'success' => false,
                'error_key' => $errorKey,
            ], 422);
        }
    
        // Trim and sanitize token
        $fcmToken = trim($request->fcm_token);
    
        try {
            // Update FCM token based on user role
            switch ($user->role_id) {
                case 1: // Client
                    $client = Client::where('user_id', $user->id)->first();
                    if ($client) {
                        $client->fcm_token = $fcmToken;
                        $client->save();
                    }
                    break;
    
                case 2: // Business Owner
                    $businessOwner = Business_Owner::where('user_id', $user->id)->first();
                    if ($businessOwner) {
                        $businessOwner->fcm_token = $fcmToken;
                        $businessOwner->save();
                    }
                    break;
    
                case 3:
                case 4: // Delivery Driver
                    $deliveryDriver = Delivery_Driver::where('user_id', $user->id)->first();
                    if ($deliveryDriver) {
                        $deliveryDriver->fcm_token = $fcmToken;
                        $deliveryDriver->save();
                    }
                    break;
    
                case 4: // Admin
                    $admin = Admin::where('user_id', $user->id)->first();
                    if ($admin) {
                        $admin->fcm_token = $fcmToken;
                        $admin->save();
                    }
                    break;
    
                case 5: // Super Admin
                    // Super admins typically don't receive push notifications
                    // But if needed, add Admin relation here
                    break;
    
                default:
                    return response()->json([
                        'success' => false,
                        'error_key' => 'api.unknown_role',
                    ], 400);
            }
    
            return response()->json([
                'success' => true,
                'message_key' => 'api.fcm_updated',
                'role_id' => $user->role_id,
            ]);
    
        } catch (\Exception $e) {
            // Log the error with context
            \Log::error('FCM token update failed for user ' . $user->id, [
                'user_id' => $user->id,
                'role_id' => $user->role_id,
                'error' => $e->getMessage(),
                'trace' => $e->getTraceAsString(),
            ]);

            return response()->json([
                'success' => false,
                'error_key' => 'api.fcm_update_failed',
                'error' => $e->getMessage(),
            ], 500);
        }
    }
    
    public function deleteAccount(Request $request)
    {
        $user = auth()->user();

        if (!$user) {
            return response()->json([
                'success' => false,
                'error_key' => 'api.user_not_found'
            ], 404);
        }

        // إذا المستخدم مازال ما طلبش الحذف
        if (!$user->deletionRequested()) {
            $user->requestDeletion();
            $user->number_phone = null; // مهم، لكن خاص save()
            $user->save(); // ✅ هادي لازم باش DB تتحدث
        }
        
        // Logout المستخدم JWT
        try {
            auth()->guard('api')->logout(); // ❗ إذا guard ديالك 'api'
        } catch (\Exception $e) {
            // fallback in case logout fails
        }


        return response()->json([
            'success' => true,
            'message' => 'api..success_account_deletion_requested',
        ]);
    }

}
