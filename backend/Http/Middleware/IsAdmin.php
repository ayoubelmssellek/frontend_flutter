<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;

class IsAdmin
{
    /**
     * Handle an incoming request.
     *
     * @param  \Illuminate\Http\Request  $request
     * @param  \Closure  $next
     * @return mixed
     */
    public function handle(Request $request, Closure $next)
    {
        // استدعاء المستخدم الحالي عبر JWT
        $user = auth()->user();

        // تحقق إذا المستخدم موجود و role_id = 4 (أدمن)
        if (!$user || $user->role_id != 4) {
            return response()->json([
                'message' => 'Unauthorized. Admin only.'
            ], 403);
        }

        // استمر في الطلب
        return $next($request);
    }
}
