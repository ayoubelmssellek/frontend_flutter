<?php

namespace App\Http\Controllers;

use App\Models\OwnerProductListing;
use Illuminate\Http\Request;

class OwnerListingController extends Controller
{
    public function index(Request $request)
    {
        $query = OwnerProductListing::with(['product', 'businessOwner']);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId) {
            $query->where('business_owner_id', $currentOwnerId);
        }

        if (!$currentOwnerId && $request->filled('business_owner_id')) {
            $query->where('business_owner_id', $request->integer('business_owner_id'));
        }

        return response()->json([
            'success' => true,
            'data' => $query->latest('id')->paginate(20),
        ]);
    }

    public function store(Request $request)
    {
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        $validated = $request->validate([
            'business_owner_id' => $currentOwnerId ? 'nullable' : 'required|exists:business_owners,id',
            'product_id' => 'required|exists:products,id',
            'base_price' => 'required|numeric|min:0',
            'is_active' => 'nullable|boolean',
        ]);

        $ownerId = $currentOwnerId ?: (int) $validated['business_owner_id'];

        $listing = OwnerProductListing::updateOrCreate(
            [
                'business_owner_id' => $ownerId,
                'product_id' => $validated['product_id'],
            ],
            [
                'base_price' => $validated['base_price'],
                'is_active' => $validated['is_active'] ?? true,
            ]
        );

        return response()->json([
            'success' => true,
            'data' => $listing->load(['product', 'businessOwner']),
        ], 201);
    }

    public function update(Request $request, int $id)
    {
        $listing = OwnerProductListing::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $listing->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $validated = $request->validate([
            'base_price' => 'sometimes|numeric|min:0',
            'is_active' => 'sometimes|boolean',
        ]);

        $listing->update($validated);

        return response()->json([
            'success' => true,
            'data' => $listing->fresh(['product', 'businessOwner']),
        ]);
    }
}
