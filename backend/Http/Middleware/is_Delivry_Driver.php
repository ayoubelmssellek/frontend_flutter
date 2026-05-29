<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class is_Delivry_Driver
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

        // تحقق إذا المستخدم موجود و role_id = 3 (سائق توصيل)
        if (!$user || !$user->deliveryDriver) {
            return response()->json([
                'message' => 'Unauthorized. Delivery driver only.'
            ], 403);
        }

        // استمر في الطلب
        return $next($request);
    }
}
