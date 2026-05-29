<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class is_Client
{
    /**
     * Handle an incoming request.
     *
     * @param  \Closure(\Illuminate\Http\Request): (\Symfony\Component\HttpFoundation\Response)  $next
     */
    public function handle(Request $request, Closure $next): Response
    {
              // استدعاء المستخدم الحالي عبر JWT
        $user = auth()->user();

        // تحقق إذا المستخدم موجود و role_id = 1 (عميل)
        if (!$user || $user->role_id != 1) {
            return response()->json([
                'message' => 'Unauthorized. Client only.'
            ], 403);
        }

        // استمر في الطلب
        return $next($request);
    }
}
