<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class BusinessOwnerCategoryController extends Controller
{
    public function attach($businessOwnerId, $categoryId)
    {
        // Validation بسيط
        if (!DB::table('business_owners')->where('id', $businessOwnerId)->exists() ||
            !DB::table('categories')->where('id', $categoryId)->exists()) {
            return response()->json(['message' => 'Business owner أو Category غير موجود'], 404);
        }

        // منع التكرار
        $exists = DB::table('business_owner_category')
                    ->where('business_owner_id', $businessOwnerId)
                    ->where('category_id', $categoryId)
                    ->exists();

        if (!$exists) {
            DB::table('business_owner_category')->insert([
                'business_owner_id' => $businessOwnerId,
                'category_id' => $categoryId,
                'created_at' => now(),
                'updated_at' => now(),
            ]);
        }

        return response()->json(['message' => 'تم الربط بنجاح']);
    }
}

