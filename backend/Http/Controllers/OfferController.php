<?php

namespace App\Http\Controllers;

use App\Models\Offer;
use App\Services\ShareLinkService;
use Illuminate\Http\Request;

class OfferController extends Controller
{
    public function __construct(private ShareLinkService $shareLinkService)
    {
    }

    public function index(Request $request)
    {
        $query = Offer::with([
            'targets.category:id,name',
            'targets.ownerProductListing.product:id,name',
            'targets.pack:id,name',
            'targets.businessOwner:id,business_name',
            'businessOwner:id,business_name'
        ]);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId) {
            $query->where('business_owner_id', $currentOwnerId);
        }

        if (!$currentOwnerId && $request->filled('business_owner_id')) {
            $query->where('business_owner_id', $request->integer('business_owner_id'));
        }

        return response()->json([
            'success' => true,
            'data' => $query->orderBy('priority')->paginate(20),
        ]);
    }

    public function store(Request $request)
    {
        $user = auth()->user();
        $isBusinessOwnerUser = $user?->role?->name === 'business_owner';
        $currentOwnerId = $isBusinessOwnerUser ? $user?->businessOwner?->id : null;

        if ($isBusinessOwnerUser && !$currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Authenticated business owner is not linked to a business_owners record.',
            ], 422);
        }

        $validated = $request->validate([
            'business_owner_id' => $isBusinessOwnerUser ? 'prohibited' : 'nullable|exists:business_owners,id',
            'name' => 'required|string|max:255',
            'type' => 'required|in:percent,fixed,bxgy,bundle,tier',
            'value' => 'nullable|numeric|min:0',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
            'priority' => 'nullable|integer|min:1',
            'is_active' => 'nullable|boolean',
            'targets' => 'nullable|array',
            'targets.*.target_type' => 'required_with:targets|in:listing,category,pack,owner',
            'targets.*.target_id' => 'required_with:targets|integer|min:1',
        ]);

        $offer = Offer::create([
            'business_owner_id' => $isBusinessOwnerUser ? $currentOwnerId : ($validated['business_owner_id'] ?? null),
            'name' => $validated['name'],
            'type' => $validated['type'],
            'value' => $validated['value'] ?? null,
            'starts_at' => $validated['starts_at'] ?? null,
            'ends_at' => $validated['ends_at'] ?? null,
            'priority' => $validated['priority'] ?? 100,
            'is_active' => $validated['is_active'] ?? true,
            'created_by' => auth()->id(),
        ]);

        if (!empty($validated['targets'])) {
            $offer->targets()->createMany($validated['targets']);
        }

        if ($offer->business_owner_id) {
            $offer->share_url = $this->shareLinkService->offerUrl((int) $offer->business_owner_id);
            $offer->save();
        }

        return response()->json([
            'success' => true,
            'data' => $offer->fresh([
                'targets.category:id,name',
                'targets.ownerProductListing.product:id,name',
                'targets.pack:id,name',
                'targets.businessOwner:id,business_name',
                'businessOwner:id,business_name'
            ]),
        ], 201);
    }

    public function update(Request $request, int $id)
    {
        $offer = Offer::findOrFail($id);
        $user = auth()->user();
        $isBusinessOwnerUser = $user?->role?->name === 'business_owner';
        $currentOwnerId = $isBusinessOwnerUser ? $user?->businessOwner?->id : null;

        if ($currentOwnerId && (int) $offer->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        if ($isBusinessOwnerUser && !$currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Authenticated business owner is not linked to a business_owners record.',
            ], 422);
        }

        $validated = $request->validate([
            'business_owner_id' => $isBusinessOwnerUser ? 'prohibited' : 'sometimes|nullable|exists:business_owners,id',
            'name' => 'sometimes|string|max:255',
            'type' => 'sometimes|in:percent,fixed,bxgy,bundle,tier',
            'value' => 'nullable|numeric|min:0',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
            'priority' => 'sometimes|integer|min:1',
            'is_active' => 'sometimes|boolean',
            'targets' => 'nullable|array',
            'targets.*.target_type' => 'required_with:targets|in:listing,category,pack,owner',
            'targets.*.target_id' => 'required_with:targets|integer|min:1',
        ]);

        if ($isBusinessOwnerUser) {
            $validated['business_owner_id'] = $currentOwnerId;
        }

        $offer->update($validated);

        if (array_key_exists('targets', $validated)) {
            $offer->targets()->delete();
            if (!empty($validated['targets'])) {
                $offer->targets()->createMany($validated['targets']);
            }
        }

        $freshOffer = $offer->fresh([
            'targets.category:id,name',
            'targets.ownerProductListing.product:id,name',
            'targets.pack:id,name',
            'targets.businessOwner:id,business_name',
            'businessOwner:id,business_name'
        ]);
        if ($freshOffer->business_owner_id && !$freshOffer->share_url) {
            $freshOffer->share_url = $this->shareLinkService->offerUrl((int) $freshOffer->business_owner_id);
            $freshOffer->save();
        }

        return response()->json([
            'success' => true,
            'data' => $freshOffer->fresh([
                'targets.category:id,name',
                'targets.ownerProductListing.product:id,name',
                'targets.pack:id,name',
                'targets.businessOwner:id,business_name',
                'businessOwner:id,business_name'
            ]),
        ]);
    }

    public function destroy(int $id)
    {
        $offer = Offer::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $offer->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $offer->delete();

        return response()->json([
            'success' => true,
            'message' => 'Offer deleted successfully',
        ]);
    }

    public function activeByBusinessOwner(int $id)
    {
        $offers = Offer::query()
            ->activeNow()
            ->where(function ($q) use ($id) {
                $q->whereNull('business_owner_id')->orWhere('business_owner_id', $id);
            })
            ->with([
                'targets.category:id,name',
                'targets.ownerProductListing.product:id,name',
                'targets.pack:id,name',
                'targets.businessOwner:id,business_name',
                'businessOwner:id,business_name'
            ])
            ->orderBy('priority')
            ->get();

        return response()->json([
            'success' => true,
            'data' => $offers,
        ]);
    }
}
