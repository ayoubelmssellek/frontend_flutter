<?php

namespace App\Http\Controllers;

use App\Models\Pack;
use App\Models\PackItem;
use App\Models\OwnerProductListing;
use App\Services\ShareLinkService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Storage;

class PackController extends Controller
{
    public function __construct(private ShareLinkService $shareLinkService)
    {
    }

    public function index(Request $request)
    {
        $query = Pack::with(['items.listing.product']);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId) {
            $query->where('business_owner_id', $currentOwnerId);
        }

        if (!$currentOwnerId && $request->filled('business_owner_id')) {
            $query->where('business_owner_id', $request->integer('business_owner_id'));
        }

        return response()->json([
            'success' => true,
            'data' => $query->paginate(20),
        ]);
    }

    public function store(Request $request)
    {
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        $validated = $request->validate([
            'business_owner_id' => $currentOwnerId ? 'nullable' : 'required|exists:business_owners,id',
            'name' => 'required|string|max:255',
            'description' => 'nullable|string',
            'image' => 'nullable|image|mimes:jpeg,png,jpg,webp|max:4096',
            'pack_price' => 'required|numeric|min:0',
            'is_active' => 'nullable|boolean',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
        ]);

        $imagePath = null;
        if ($request->hasFile('image')) {
            $imagePath = $request->file('image')->store('packs', 'public');
        }

        $pack = Pack::create([
            'business_owner_id' => $currentOwnerId ?: $validated['business_owner_id'],
            'name' => $validated['name'],
            'description' => $validated['description'] ?? null,
            'image' => $imagePath,
            'pack_price' => $validated['pack_price'],
            'is_active' => $validated['is_active'] ?? true,
            'starts_at' => $validated['starts_at'] ?? null,
            'ends_at' => $validated['ends_at'] ?? null,
        ]);

        $pack->share_url = $this->shareLinkService->packUrl((int) $pack->business_owner_id, (int) $pack->id);
        $pack->save();

        return response()->json([
            'success' => true,
            'data' => $pack->fresh(),
        ], 201);
    }

    public function update(Request $request, int $id)
    {
        $pack = Pack::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $pack->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $validated = $request->validate([
            'name' => 'sometimes|string|max:255',
            'description' => 'nullable|string',
            'image' => 'nullable|image|mimes:jpeg,png,jpg,webp|max:4096',
            'pack_price' => 'sometimes|numeric|min:0',
            'is_active' => 'sometimes|boolean',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
        ]);

        if ($request->hasFile('image')) {
            if ($pack->image && Storage::disk('public')->exists($pack->image)) {
                Storage::disk('public')->delete($pack->image);
            }
            $validated['image'] = $request->file('image')->store('packs', 'public');
        }

        $pack->update($validated);

        $freshPack = $pack->fresh();
        if (!$freshPack->share_url) {
            $freshPack->share_url = $this->shareLinkService->packUrl((int) $freshPack->business_owner_id, (int) $freshPack->id);
            $freshPack->save();
        }

        return response()->json([
            'success' => true,
            'data' => $freshPack->fresh(['items.listing.product']),
        ]);
    }

    public function destroy(int $id)
    {
        $pack = Pack::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $pack->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $pack->delete();

        return response()->json([
            'success' => true,
            'message' => 'Pack deleted successfully',
        ]);
    }

    public function addItem(Request $request, int $id)
    {
        $pack = Pack::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $pack->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $validated = $request->validate([
            'owner_product_listing_id' => 'required|exists:owner_product_listings,id',
            'quantity' => 'required|integer|min:1',
            'snapshot_price' => 'nullable|numeric|min:0',
        ]);

        $listing = OwnerProductListing::findOrFail($validated['owner_product_listing_id']);

        if ((int) $listing->business_owner_id !== (int) $pack->business_owner_id) {
            return response()->json([
                'success' => false,
                'message' => 'Listing must belong to the same owner as the pack',
            ], 422);
        }

        $item = PackItem::updateOrCreate(
            [
                'pack_id' => $pack->id,
                'owner_product_listing_id' => $listing->id,
            ],
            [
                'quantity' => $validated['quantity'],
                'snapshot_price' => $validated['snapshot_price'] ?? $listing->base_price,
            ]
        );

        return response()->json([
            'success' => true,
            'data' => $item->load('listing.product'),
        ], 201);
    }

    public function removeItem(int $id, int $itemId)
    {
        $pack = Pack::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $pack->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $item = PackItem::query()
            ->where('pack_id', $pack->id)
            ->where('id', $itemId)
            ->firstOrFail();

        $item->delete();

        return response()->json([
            'success' => true,
            'message' => 'Pack item deleted successfully',
        ]);
    }

    public function byBusinessOwner(int $id)
    {
        $packs = Pack::query()
            ->activeNow()
            ->where('business_owner_id', $id)
            ->with(['items.listing.product'])
            ->get();

        return response()->json([
            'success' => true,
            'data' => $packs,
        ]);
    }
}
