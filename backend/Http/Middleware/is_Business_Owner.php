<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class is_Business_Owner
{
    /**
     * Handle an incoming request.
     */
    public function handle(Request $request, Closure $next): Response
    {
        $user = auth()->user();

        // role_id = 2 => business owner
        if (!$user || $user->role_id != 2) {
            return response()->json([
                'message' => 'Unauthorized. Business Owner only.'
            ], 403);
        }

        return $next($request);
    }
}
