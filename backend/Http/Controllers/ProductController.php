<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\Product;
use App\Models\Business_Owner;
use App\Models\OwnerProductListing;
use App\Models\Offer;
use App\Services\PricingEngine;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\DB;

class ProductController extends Controller
{
    public function index()
    {
        $products = Product::with(['category', 'businessOwners.businessType'])->get()->map(function ($product) {
            return [
                'id' => $product->id,
                'name' => $product->name,
                'image' => $product->image,
                'price' => $product->price,
                'category_id' => $product->category_id,
                // Category details
                'category' => $product->category ? [
                    'id' => $product->category->id,
                    'name' => $product->category->name,
                    'image' => $product->category->image,
                ] : null,
                // List of business owners associated with this product
                'business_owners' => $product->businessOwners->map(function ($owner) {
                    return [
                        'id' => $owner->id,
                        'business_name' => $owner->business_name,
                        'business_type_name' => optional($owner->businessType)->type_name,
                        'avatar' => $owner->avatar,
                        'cover_image' => $owner->cover_image,
                        'is_active' => $owner->is_active,
                    ];
                }),
            ];
        });

        return response()->json($products);
    }

    // Add product
    public function store(Request $request)
    {
        $request->validate([
            'name' => 'required|string|max:255',
            'image' => 'nullable|image|mimes:jpg,png,jpeg,webp|max:2048',
            'price' => 'required|numeric|min:0',
            'category_id' => 'required|exists:categories,id',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'exists:business_owners,id',
        ]);

        DB::beginTransaction();

        try {
            // Create the product
            $product = new Product();
            $product->name = $request->name;
            $product->price = $request->price;
            $product->category_id = $request->category_id;

            if ($request->hasFile('image')) {
                $imagePath = $request->file('image')->store('products', 'public');
                $product->image = $imagePath;
            }

            $product->save(); // Must save before attaching relationships to have an ID

            // Link product to business owners if IDs are provided
            if ($request->has('business_owner_ids')) {
                $product->businessOwners()->sync($request->business_owner_ids);
            }

            DB::commit();

            return response()->json([
                'message' => 'Product created successfully',
                'product' => $product->load(['category', 'businessOwners'])
            ], 201);

        } catch (\Exception $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'An error occurred while creating the product',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    // Update product - Apply same logic as category and business owner controllers
    public function update(Request $request, $id)
    {
        // Apply the same logic as your category update
        if ($request->has('business_owner_ids') && empty($request->business_owner_ids)) {
            $request->merge(['business_owner_ids' => []]);
        }

        $request->validate([
            'name' => 'sometimes|string|max:255',
            'price' => 'sometimes|numeric|min:0',
            'category_id' => 'sometimes|exists:categories,id',
            'image' => 'nullable|image|mimes:jpeg,png,jpg|max:2048',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'exists:business_owners,id',
        ]);

        DB::beginTransaction();

        try {
            $product = Product::findOrFail($id);

            // Update image if provided
            if ($request->hasFile('image')) {
                // Delete old image if exists
                if ($product->image && Storage::disk('public')->exists($product->image)) {
                    Storage::disk('public')->delete($product->image);
                }
                $product->image = $request->file('image')->store('products', 'public');
            }

            // Update other fields
            $product->name = $request->name ?? $product->name;
            $product->price = $request->price ?? $product->price;
            $product->category_id = $request->category_id ?? $product->category_id;
            $product->save();

            // Update associated business owners - same logic as category update
            $product->businessOwners()->sync($request->business_owner_ids);

            DB::commit();

            return response()->json([
                'message' => 'Product updated successfully ✅',
                'product' => $product->load(['category', 'businessOwners'])
            ]);

        } catch (\Exception $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'An error occurred while updating the product',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    // Delete product
    public function destroy($id)
    {
        DB::beginTransaction();

        try {
            $product = Product::findOrFail($id);

            // Delete image if exists
            if ($product->image && Storage::disk('public')->exists($product->image)) {
                Storage::disk('public')->delete($product->image);
            }

            // Remove any links with business owners
            $product->businessOwners()->detach();

            // Delete the product
            $product->delete();

            DB::commit();

            return response()->json([
                'message' => 'Product deleted successfully',
            ], 200);

        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json([
                'message' => 'An error occurred while deleting, please try again later',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

public function getProductsByBusinessOwner($id)
{
    $businessOwner = Business_Owner::with('businessType')->find($id);

    if (!$businessOwner) {
        return response()->json([
            'success' => false,
            'error_key' => 'business_owner.not_found',
        ], 404);
    }

    // IDs المنتجات المرتبطة بالـ owner
    $ownerProductIds = $businessOwner->products()->distinct('products.id')->pluck('products.id')->flip();

    $pricingEngine = new PricingEngine();

    $ownerListings = OwnerProductListing::query()
        ->where('business_owner_id', $businessOwner->id)
        ->where('is_active', true)
        ->get(['id', 'product_id', 'base_price'])
        ->keyBy('product_id');

    $appliedOfferIds = [];

    $products = $businessOwner->products()
        ->select('products.*')
        ->distinct('products.id')
        ->with([
            'category.childCategories.products' => function ($query) use ($ownerProductIds) {
                $query->whereIn('products.id', $ownerProductIds->keys());
            }
        ])
        ->get()
        ->map(function ($product) use ($businessOwner, $ownerListings, $pricingEngine, &$appliedOfferIds) {

            $listing = $ownerListings->get($product->id);
            $listingId = $listing?->id;
            $basePrice = (float) ($listing?->base_price ?? $product->price);

            $offerResult = $pricingEngine->applyBestItemOffer($basePrice, [
                'listing_id' => $listingId,
                'category_id' => $product->category_id,
                'business_owner_id' => $businessOwner->id,
            ]);

            if (!empty($offerResult['offer_id'])) {
                $appliedOfferIds[(int) $offerResult['offer_id']] = true;
            }

            $childProducts = collect();

            if ($product->category && $product->category->childCategories) {
                foreach ($product->category->childCategories as $childCat) {

                    $childProducts = $childProducts->merge(
                        $childCat->products->map(function ($childProduct) use ($businessOwner, $ownerListings, $pricingEngine, &$appliedOfferIds) {
                            $childListing  = $ownerListings->get($childProduct->id);
                            $childListingId = $childListing?->id;
                            $childBasePrice = (float) ($childListing?->base_price ?? $childProduct->price);

                            $childOfferResult = $pricingEngine->applyBestItemOffer($childBasePrice, [
                                'listing_id'       => $childListingId,
                                'category_id'      => $childProduct->category_id,
                                'business_owner_id' => $businessOwner->id,
                            ]);

                            if (!empty($childOfferResult['offer_id'])) {
                                $appliedOfferIds[(int) $childOfferResult['offer_id']] = true;
                            }

                            return [
                                'id'              => $childProduct->id,
                                'product_name'    => $childProduct->name,
                                'image'           => $childProduct->image,
                                'price'           => $childBasePrice,
                                'base_price'      => round($childBasePrice, 2),
                                'discount_amount' => round((float) $childOfferResult['discount'], 2),
                                'final_price'     => round((float) $childOfferResult['final_line_total'], 2),
                                'applied_offer_id'   => $childOfferResult['offer_id'],
                                'has_offer'          => !empty($childOfferResult['offer_id']),
                                'offer_target_type'  => $childOfferResult['offer_target_type'] ?? null,
                                'offer_target_name'  => $childOfferResult['offer_target_name'] ?? null,
                            ];
                        })
                    );
                }
            }

            return [
                'id' => $product->id,
                'product_name' => $product->name,
                'image' => $product->image,
                'price' => $basePrice,
                'base_price' => round($basePrice, 2),
                'discount_amount' => round((float) $offerResult['discount'], 2),
                'final_price' => round((float) $offerResult['final_line_total'], 2),
                'applied_offer_id'  => $offerResult['offer_id'],
                'has_offer'         => !empty($offerResult['offer_id']),
                'offer_target_type' => $offerResult['offer_target_type'] ?? null,
                'offer_target_name' => $offerResult['offer_target_name'] ?? null,
                'type_name' => optional($businessOwner->businessType)->type_name,
                'category_name' => $product->category->name ?? null,
                'child_products' => $childProducts->unique('id')->values()
            ];
        });

    $offersById = Offer::query()
        ->whereIn('id', array_keys($appliedOfferIds))
        ->get(['id', 'name', 'type', 'value'])
        ->keyBy('id');

    $products = $products->map(function ($item) use ($offersById) {
        $offer = $item['applied_offer_id'] ? ($offersById[$item['applied_offer_id']] ?? null) : null;

        $item['offer'] = $offer ? [
            'id'    => $offer->id,
            'name'  => $offer->name,
            'type'  => $offer->type,
            'value' => (float) $offer->value,
            'category_name' => ($item['offer_target_type'] ?? null) === 'category' ? ($item['offer_target_name'] ?? null) : null,
            'product_name' => ($item['offer_target_type'] ?? null) === 'listing' ? ($item['offer_target_name'] ?? null) : null,
        ] : null;

        // Attach offer object to each child product as well
        if (!empty($item['child_products'])) {
            $item['child_products'] = collect($item['child_products'])->map(function ($child) use ($offersById) {
                $childOffer = !empty($child['applied_offer_id']) ? ($offersById[$child['applied_offer_id']] ?? null) : null;
                $child['offer'] = $childOffer ? [
                    'id'    => $childOffer->id,
                    'name'  => $childOffer->name,
                    'type'  => $childOffer->type,
                    'value' => (float) $childOffer->value,
                    'category_name' => ($child['offer_target_type'] ?? null) === 'category' ? ($child['offer_target_name'] ?? null) : null,
                    'product_name' => ($child['offer_target_type'] ?? null) === 'listing' ? ($child['offer_target_name'] ?? null) : null,
                ] : null;
                return $child;
            })->values();
        }

        return $item;
    })->values();

    return response()->json([
        'success' => true,
        'message_key' => 'products.fetched_successfully',
        'data' => $products,
    ]);
}




    // Get products by category
    public function getProductsByCategory($categoryId)
    {
        $products = Product::where('category_id', $categoryId)
            ->with(['category', 'businessOwners'])
            ->get()
            ->map(function ($product) {
                return [
                    'id' => $product->id,
                    'name' => $product->name,
                    'image' => $product->image,
                    'price' => $product->price,
                    'category' => $product->category ? [
                        'id' => $product->category->id,
                        'name' => $product->category->name,
                    ] : null,
                    'business_owners' => $product->businessOwners->map(function ($owner) {
                        return [
                            'id' => $owner->id,
                            'business_name' => $owner->business_name,
                            'is_active' => $owner->is_active,
                        ];
                    }),
                ];
            });

        return response()->json($products);
    }
}