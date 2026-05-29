<?php

namespace App\Http\Controllers;

use App\Models\PromotionalBanner;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Storage;


class PromotionalBannerController extends Controller
{
    /**
     * عرض كل البنرات حسب اللغة (becouse the user can change the language in the app )
     */
public function getPromotionalBannerForUsers(Request $request)
{
    $language = $request->header('Accept-Language', 'ar');
    $storeId = $request->query('store_id');

    $supportedLanguages = ['ar', 'en', 'fr'];
    if (!in_array($language, $supportedLanguages, true)) {
        $language = 'ar';
    }

    if ($storeId !== null) {
        $request->validate([
            'store_id' => 'integer|exists:business_owners,id',
        ]);
        $storeId = (int) $storeId;
    }

    $cacheStorePart = $storeId !== null ? "store_{$storeId}" : 'global';
    $cacheKey = "promotional_banners_{$language}_{$cacheStorePart}";

    $banners = Cache::remember($cacheKey, 60, function () use ($language, $storeId) {
        $query = PromotionalBanner::query()
            ->where('language', $language)
            ->where('active', true)
            ->where(function ($q) {
                $q->whereNull('starts_at')->orWhere('starts_at', '<=', now());
            })
            ->where(function ($q) {
                $q->whereNull('ends_at')->orWhere('ends_at', '>=', now());
            });

        if ($storeId !== null) {
            // Store context: global banners + this store banners
            $query->where(function ($q) use ($storeId) {
                $q->whereNull('store_id')
                  ->orWhere('store_id', $storeId);
            });
        } else {
            // General context: include all active banners
            $query->where(function ($q) {
                $q->whereNull('store_id')
                  ->orWhereNotNull('store_id');
            });
        }

        return $query
            ->orderBy('display_order')
            ->get([
                'id',
                'store_id',
                'image_url',
                'language',
                'active',
                'display_order',
                'starts_at',
                'ends_at',
            ]);
    });

    return response()->json([
        'success' => true,
        'data' => $banners,
    ]);
}

    // get Promotional Banner For Admin dashboard without checking the lang from header because the admin can see all the banners
    public function index()
    {
      $promotionalBanners = PromotionalBanner::orderBy('display_order')->get();
      return response()->json(['success' => true, 'data' => $promotionalBanners]);
    }


    /**
     * إنشاء بنر جديد
     */
    public function store(Request $request)
    {
        $request->validate([
            'language' => 'required|in:ar,en,fr',
            'store_id' => 'nullable|integer|exists:business_owners,id',
            'display_order' => 'required|integer',
            'active' => 'required|boolean',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
            'image' => 'required|image|max:2048', // 2MB max
        ]);

        DB::beginTransaction();
        try {
            $banner = new PromotionalBanner();
            $banner->language = $request->language;
            $banner->store_id = $request->store_id;
            $banner->display_order = $request->display_order;
            $banner->active = $request->active;
            $banner->starts_at = $request->starts_at;
            $banner->ends_at = $request->ends_at;

            if ($request->hasFile('image')) {
                $imagePath = $request->file('image')->store('promotional_banners_'.$banner->language, 'public');
                $banner->image_url = $imagePath;            }

            $banner->save();

            DB::commit();
            return response()->json(['success' => true, 'data' => $banner]);
        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json(['success' => false, 'message' => $e->getMessage()], 500);
        }
    }

    /**
     * تحديث بنر موجود
     */
    public function update(Request $request, $id)
    {
        $banner = PromotionalBanner::findOrFail($id);

        $request->validate([
            'language' => 'sometimes|in:ar,en,fr',
            'store_id' => 'sometimes|nullable|integer|exists:business_owners,id',
            'display_order' => 'sometimes|integer',
            'active' => 'sometimes|boolean',
            'starts_at' => 'nullable|date',
            'ends_at' => 'nullable|date|after_or_equal:starts_at',
            'image' => 'nullable|image|max:2048',
        ]);

        DB::beginTransaction();
        try {
            $banner->language = $request->language ?? $banner->language;
            if ($request->has('store_id')) {
                $banner->store_id = $request->store_id;
            }
            $banner->display_order = $request->display_order ?? $banner->display_order;
            $banner->active = $request->has('active') ? $request->active : $banner->active;
            $banner->starts_at = $request->starts_at ?? $banner->starts_at;
            $banner->ends_at = $request->ends_at ?? $banner->ends_at;
            if ($request->hasFile('image')) {

                // حذف الصورة القديمة
                if ($banner->image_url) {
                    Storage::disk('public')->delete($banner->image_url);
                }

                $imagePath = $request->file('image')
                    ->store('promotional_banners_'.$banner->language, 'public');

                $banner->image_url = $imagePath; // بدون Storage::url
            }

            $banner->save();

            DB::commit();
            return response()->json(['success' => true, 'data' => $banner]);
        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json(['success' => false, 'message' => $e->getMessage()], 500);
        }
    }

    /**
     * حذف بنر
     */
    public function destroy($id)
    {
        $banner = PromotionalBanner::findOrFail($id);

        DB::beginTransaction();
        try {
            if ($banner->image_url) {
                Storage::disk('public')->delete($banner->image_url);
            }

            $banner->delete();

            DB::commit();
            return response()->json(['success' => true, 'message' => 'Banner deleted']);
        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json(['success' => false, 'message' => $e->getMessage()], 500);
        }
    }
}