<?php

namespace App\Http\Middleware;

use Closure;

class VerifyAppKey
{
    public function handle($request, Closure $next)
    {
        $appSecret = $request->header('XAppSecret');

        if (!$appSecret || $appSecret !== env('APP_MOBILE_SECRET')) {
            return response()->json(['error' => 'Unauthorized app'], 401);
        }

        return $next($request);
    }
}