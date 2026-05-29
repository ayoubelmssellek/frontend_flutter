<?php

namespace App\Http\Controllers;

use App\Models\PromoCode;
use App\Services\PromoCodeService;
use App\Services\ShareLinkService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Validator;

class PromoCodeController extends Controller
{
    public function __construct(
        private PromoCodeService $promoCodeService,
        private ShareLinkService $shareLinkService
    )
    {
    }

    public function index(Request $request)
    {
        $query = PromoCode::query()->withCount('redemptions');
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId) {
            $query->where('business_owner_id', $currentOwnerId);
        }

        if (!$currentOwnerId && $request->filled('business_owner_id')) {
            $query->where('business_owner_id', $request->integer('business_owner_id'));
        }

        $paginator = $query->latest()->paginate(20);

        $paginator->getCollection()->transform(function ($promo) {
            $usedCount = (int) ($promo->redemptions_count ?? 0);
            $promo->setAttribute('used_count', $usedCount);

            if (is_null($promo->usage_limit_total)) {
                $promo->setAttribute('usage_left', null);
            } else {
                $promo->setAttribute('usage_left', max(0, (int) $promo->usage_limit_total - $usedCount));
            }

            return $promo;
        });

        return response()->json([
            'success' => true,
            'data' => $paginator,
        ]);
    }

    public function store(Request $request)
    {
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        $validator = Validator::make($request->all(), [
            'code' => 'required|string|max:50|unique:promo_codes,code',
            'business_owner_id' => $currentOwnerId ? 'nullable' : 'nullable|exists:business_owners,id',
            'name' => 'nullable|string|max:255',
            'discount_type' => 'required|in:percent,fixed',
            'discount_value' => 'required|numeric|min:0',
            'max_discount_amount' => 'nullable|numeric|min:0',
            'min_order_subtotal' => 'nullable|numeric|min:0',
            'usage_limit_total' => 'nullable|integer|min:1',
            'usage_limit_per_user' => 'nullable|integer|min:1',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
            'is_active' => 'nullable|boolean',
            'first_order_only' => 'nullable|boolean',
        ]);

        if ($validator->fails()) {
            return response()->json([
                'success' => false,
                'message' => 'Validation failed',
                'errors' => $validator->errors(),
            ], 422);
        }

        $validated = $validator->validated();

        $promoCode = PromoCode::create(array_merge($validated, [
            'created_by' => auth()->id(),
            'business_owner_id' => $currentOwnerId ?: ($validated['business_owner_id'] ?? null),
            'code' => strtoupper(trim($validated['code'])),
        ]));

        $promoCode->share_url = $this->shareLinkService->promoUrl($promoCode->code);
        $promoCode->save();

        return response()->json([
            'success' => true,
            'data' => $promoCode->fresh(),
        ], 201);
    }

    public function update(Request $request, int $id)
    {
        $promoCode = PromoCode::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $promoCode->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $validated = $request->validate([
            'name' => 'sometimes|nullable|string|max:255',
            'discount_type' => 'sometimes|in:percent,fixed',
            'discount_value' => 'sometimes|numeric|min:0',
            'max_discount_amount' => 'nullable|numeric|min:0',
            'min_order_subtotal' => 'nullable|numeric|min:0',
            'usage_limit_total' => 'nullable|integer|min:1',
            'usage_limit_per_user' => 'nullable|integer|min:1',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
            'is_active' => 'sometimes|boolean',
            'first_order_only' => 'sometimes|boolean',
        ]);

        $promoCode->update($validated);

        if (!$promoCode->share_url) {
            $promoCode->share_url = $this->shareLinkService->promoUrl($promoCode->code);
            $promoCode->save();
        }

        return response()->json([
            'success' => true,
            'data' => $promoCode->fresh(),
        ]);
    }

    public function destroy(int $id)
    {
        $promoCode = PromoCode::findOrFail($id);
        $currentOwnerId = auth()->user()?->businessOwner?->id;

        if ($currentOwnerId && (int) $promoCode->business_owner_id !== (int) $currentOwnerId) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized',
            ], 403);
        }

        $promoCode->delete();

        return response()->json([
            'success' => true,
            'message' => 'Promo code deleted successfully',
        ]);
    }

    public function validateCode(Request $request)
    {
        $validated = $request->validate([
            'code' => 'required|string',
            'subtotal' => 'required|numeric|min:0',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'integer|min:1',
        ]);

        $result = $this->promoCodeService->validateAndResolve(
            $validated['code'],
            auth()->user(),
            (float) $validated['subtotal'],
            $validated['business_owner_ids'] ?? []
        );

        if (!$result['valid']) {
            return response()->json([
                'success' => false,
                'message' => $result['message'],
            ], 422);
        }

        $promoCode = $result['promo_code'];
        $discount = $this->promoCodeService->calculateDiscount($promoCode, (float) $validated['subtotal']);

        return response()->json([
            'success' => true,
            'message' => $result['message'],
            'data' => [
                'promo_code_id' => $promoCode->id,
                'code' => $promoCode->code,
                'discount_type' => $promoCode->discount_type,
                'discount_value' => $promoCode->discount_value,
                'discount_amount' => $discount,
            ],
        ]);
    }
}
