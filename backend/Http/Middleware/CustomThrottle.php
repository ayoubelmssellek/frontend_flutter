<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Cache\RateLimiter;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class CustomThrottle
{
    protected $limiter;

    public function __construct(RateLimiter $limiter)
    {
        $this->limiter = $limiter;
    }

    public function handle(Request $request, Closure $next, $maxAttempts = 5, $decayMinutes = 1)
    {
        $key = $this->resolveRequestSignature($request);

        if ($this->limiter->tooManyAttempts($key, $maxAttempts)) {
            return response()->json([
                'status' => 'error',
                'message' => 'لقد تجاوزت الحد المسموح من الطلبات. حاول مرة أخرى بعد قليل.'
            ], Response::HTTP_TOO_MANY_REQUESTS);
        }

        $this->limiter->hit($key, $decayMinutes * 60);

        $response = $next($request);

        // Optional: Add headers similar to default Throttle middleware
        $remaining = $this->limiter->retriesLeft($key, $maxAttempts);
        $response->headers->set('X-RateLimit-Limit', $maxAttempts);
        $response->headers->set('X-RateLimit-Remaining', $remaining);

        return $response;
    }

    protected function resolveRequestSignature(Request $request)
    {
        // Scope rate-limit key by IP + route + method and target identity when present.
        $identifier = (string) (
            $request->input('number_phone')
            ?? $request->input('phone')
            ?? $request->input('email')
            ?? $request->input('user_id')
            ?? $request->input('firebase_uid')
            ?? 'anonymous'
        );

        $fingerprint = implode('|', [
            $request->ip(),
            $request->method(),
            $request->path(),
            $identifier,
        ]);

        return sha1($fingerprint);
    }
}
