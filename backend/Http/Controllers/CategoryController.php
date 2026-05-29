<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\Category;
use App\Models\BusinessOwnerCategory;
use Illuminate\Support\Facades\Storage;
use App\Http\Controllers\BusinessOwnerCategoryController;
use Illuminate\Support\Facades\DB;



class CategoryController extends Controller
{
    public function index()
    {
        $categories = Category::with(['businessOwners.businessType','childCategories'])->get()->map(function ($category) {
            return [
                'id' => $category->id,
                'name' => $category->name,
                'image' => $category->image,
                'business_type_id' => $category->business_type_id,
                // لائحة المالكين المرتبطين بهذه الفئة
                'business_owners' => $category->businessOwners->map(function ($owner) {
                    return [
                        'id' => $owner->id,
                        'business_name' => $owner->business_name,
                        'business_type_name' => optional($owner->businessType)->type_name,
                    ];
                }),
                // لائحة الفئات الفرعية المرتبطة بهذه الفئة
                'child_categories' => $category->childCategories->map(function ($child) {
                    return [  
                        'id' => $child->id,
                        'name' => $child->name,
                    ];
                }),
            ];
        });

        return response()->json($categories);
    }


    // add category
    public function store(Request $request)
    {
        $request->validate([
            'name' => 'required|string|max:255',
            'image' => 'nullable|image|mimes:jpg,png,jpeg|max:2048',
            'business_type_id' => 'required|exists:business_types,id',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'exists:business_owners,id',
            'child_category_ids' => 'nullable|array',
            'child_category_ids.*' => 'exists:categories,id',
        ]);

        DB::beginTransaction();

        try {
            // إنشاء الفئة
            $category = new Category();
            $category->name = $request->name;
            $category->business_type_id = $request->business_type_id;

            if ($request->hasFile('image')) {
                $imagePath = $request->file('image')->store('categories', 'public');
                $category->image = $imagePath;
            }

            $category->save(); // لازم تتخزن قبل الربط باش يكون عندها ID

            // ربط الفئة بالمالكين إذا عطيت IDs
            if ($request->has('business_owner_ids')) {
              $category->businessOwners()->sync($request->business_owner_ids);
            }
            // ربط الفئة بالفئات الفرعية إذا عطيت IDs
            if ($request->has('child_category_ids')) {
              $category->childCategories()->sync($request->child_category_ids);
            }

            DB::commit();

            return response()->json(['message' => 'Category created successfully'], 201);

        } catch (\Exception $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'حدث خطأ أثناء إنشاء الفئة',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    // update category
   public function update(Request $request, $id)
    {
        if ($request->has('business_owner_ids') && empty($request->business_owner_ids)) {
            $request->merge(['business_owner_ids' => []]);
        }
        if( $request->has('child_category_ids') && empty($request->child_category_ids)) {
            $request->merge(['child_category_ids' => []]);
        }

        $request->validate([
            'name' => 'sometimes|string|max:255',
            'business_type_id' => 'sometimes|exists:business_types,id',
            'image' => 'nullable|image|mimes:jpeg,png,jpg|max:2048',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'exists:business_owners,id',
            'child_category_ids' => 'nullable|array',
            'child_category_ids.*' => 'exists:categories,id',
        ]);

        DB::beginTransaction();

        try {
            $category = Category::findOrFail($id);

            // تحديث الصورة إذا أُرسلت
            if ($request->hasFile('image')) {
                if ($category->image && Storage::exists($category->image)) {
                    Storage::delete($category->image);
                }
                $category->image = $request->file('image')->store('categories', 'public');
            }

            // تحديث باقي الحقول
            $category->name = $request->name ?? $category->name;
            $category->business_type_id = $request->business_type_id ?? $category->business_type_id;
            $category->save();

            // تحديث المالكين المرتبطين
            $category->businessOwners()->sync($request->business_owner_ids);
            // تحديث الفئات الفرعية المرتبطة
            $category->childCategories()->sync($request->child_category_ids);
    
          

            DB::commit();

            return response()->json([
                'message' => 'Category updated successfully ✅',
                'category' => $category
            ]);

        } catch (\Exception $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'حدث خطأ أثناء تحديث الفئة',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    public function destroy($id)
    {
        DB::beginTransaction();

        try {
            $category = Category::findOrFail($id);

            // حذف الصورة لو موجودة
            if ($category->image && Storage::exists($category->image)) {
                Storage::delete($category->image);
            }

            // حذف أي روابط مع المالكين
            $category->businessOwners()->detach();
            // حذف أي روابط مع الفئات الفرعية
            $category->childCategories()->detach();
            $category->parentCategories()->detach();

            // حذف الفئة
            $category->delete();

            DB::commit();

            return response()->json([
                'message' => 'تم حذف الفئة بنجاح',
            ], 200);

        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json([
                'message' => 'حدث خطأ أثناء الحذف، يرجى المحاولة لاحقًا',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    
    

}
