<?php

namespace App\Http\Controllers;

use App\Models\FeatureFlag;
use Illuminate\Http\Request;
use Illuminate\Http\JsonResponse;

class FeatureFlagsController extends Controller
{
    /**
     * Public endpoint — returns all feature flags as key-value pairs.
     * Results are cached for 1 hour.
     *
     * GET /api/app-feature-flags
     */
    public function index(): JsonResponse
    {
        $flags = cache()->remember('feature_flags', 3600, function () {
            return FeatureFlag::all(['key', 'value'])
                ->pluck('value', 'key');
        });

        return response()->json([
            'success' => true,
            'flags'   => $flags,
        ]);
    }

    /**
     * Admin endpoint — returns all flags with full details.
     *
     * GET /api/admin/feature-flags
     */
    public function adminIndex(): JsonResponse
    {
        $flags = FeatureFlag::orderBy('group')->orderBy('key')->get();

        return response()->json([
            'success' => true,
            'flags'   => $flags,
        ]);
    }

    /**
     * Admin endpoint — updates a single flag's value and clears the cache.
     *
     * PUT /api/admin/feature-flags
     * Body: { "key": "show_track_order", "value": false }
     */
    public function update(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'key'   => 'required|string|exists:feature_flags,key',
            'value' => 'required|boolean',
        ]);

        $flag = FeatureFlag::where('key', $validated['key'])->firstOrFail();
        $flag->update(['value' => $validated['value']]);

        cache()->forget('feature_flags');

        return response()->json([
            'success' => true,
            'message' => 'Feature flag updated successfully.',
            'flag'    => $flag->fresh(),
        ]);
    }
}
