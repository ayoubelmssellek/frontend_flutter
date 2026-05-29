<?php

namespace App\Http\Controllers;

use App\Models\Business_Owner;
use App\Models\Subcategory;
use App\Models\SubcategoryTranslation;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;

class SubcategoryController extends Controller
{
    public function index()
    {
        $subcategories = Subcategory::with([
                'businessType:id,type_name',
                'businessOwners:id,business_name,business_type_id',
                'translations:id,subcategory_id,language,name,image',
            ])
            ->orderByDesc('id')
            ->get()
            ->map(function ($subcategory) {
                $translations = $subcategory->translations->keyBy('language');
                $primary = $translations->get('ar') ?? $subcategory->translations->first();

                return [
                    'id' => $subcategory->id,
                    'name' => $primary->name ?? $subcategory->name,
                    'image' => $primary->image ?? $subcategory->image,
                    'is_active' => (bool) $subcategory->is_active,
                    'business_type_id' => $subcategory->business_type_id,
                    'business_type_name' => $subcategory->businessType->type_name ?? null,
                    'translations' => $subcategory->translations->map(function ($translation) {
                        return [
                            'language' => $translation->language,
                            'name' => $translation->name,
                            'image' => $translation->image,
                        ];
                    })->values(),
                    'business_owners' => $subcategory->businessOwners->map(function ($owner) {
                        return [
                            'id' => $owner->id,
                            'business_name' => $owner->business_name,
                            'business_type_id' => $owner->business_type_id,
                        ];
                    })->values(),
                    'created_at' => $subcategory->created_at,
                ];
            });

        return response()->json($subcategories);
    }

    public function store(Request $request)
    {
        $validated = $request->validate([
            'name_ar' => 'required|string|max:255',
            'name_en' => 'nullable|string|max:255',
            'name_fr' => 'nullable|string|max:255',
            'business_type_id' => 'required|exists:business_types,id',
            'image' => 'nullable|image|mimes:jpg,png,jpeg,webp|max:2048',
            'is_active' => 'nullable|boolean',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'exists:business_owners,id',
        ]);

        $ownerIds = $validated['business_owner_ids'] ?? [];
        $this->validateOwnersBelongToType($ownerIds, (int) $validated['business_type_id']);

        DB::beginTransaction();

        try {
            $subcategory = new Subcategory();
            $subcategory->name = $validated['name_ar'];
            $subcategory->language = 'ar';
            $subcategory->business_type_id = $validated['business_type_id'];
            $subcategory->is_active = array_key_exists('is_active', $validated) ? (bool) $validated['is_active'] : true;

            if ($request->hasFile('image')) {
                $subcategory->image = $request->file('image')->store('subcategories', 'public');
            }

            $subcategory->save();
            $subcategory->businessOwners()->sync($ownerIds);

            foreach (['ar', 'en', 'fr'] as $lang) {
                $nameKey = 'name_' . $lang;

                $nameValue = $validated[$nameKey] ?? null;

                if (!empty($nameValue)) {
                    SubcategoryTranslation::create([
                        'subcategory_id' => $subcategory->id,
                        'language' => $lang,
                        'name' => $nameValue,
                        'image' => $subcategory->image,
                    ]);
                }
            }

            DB::commit();

            return response()->json([
                'message' => 'Subcategory created successfully',
                'subcategory' => $subcategory->load([
                    'businessType:id,type_name',
                    'businessOwners:id,business_name,business_type_id',
                    'translations:id,subcategory_id,language,name,image',
                ]),
            ], 201);
        } catch (\Throwable $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'Failed to create subcategory',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    public function update(Request $request, $id)
    {
        $subcategory = Subcategory::findOrFail($id);

        $validated = $request->validate([
            'name_ar' => 'required|string|max:255',
            'name_en' => 'nullable|string|max:255',
            'name_fr' => 'nullable|string|max:255',
            'business_type_id' => 'required|exists:business_types,id',
            'image' => 'nullable|image|mimes:jpg,png,jpeg,webp|max:2048',
            'is_active' => 'nullable|boolean',
            'business_owner_ids' => 'nullable|array',
            'business_owner_ids.*' => 'exists:business_owners,id',
        ]);

        $ownerIds = $validated['business_owner_ids'] ?? [];
        $this->validateOwnersBelongToType($ownerIds, (int) $validated['business_type_id']);

        DB::beginTransaction();

        try {
            $subcategory->name = $validated['name_ar'];
            $subcategory->language = 'ar';
            $subcategory->business_type_id = $validated['business_type_id'];
            $subcategory->is_active = array_key_exists('is_active', $validated) ? (bool) $validated['is_active'] : $subcategory->is_active;

            if ($request->hasFile('image')) {
                if ($subcategory->image) {
                    Storage::disk('public')->delete($subcategory->image);
                }
                $subcategory->image = $request->file('image')->store('subcategories', 'public');
            }

            $subcategory->save();
            $subcategory->businessOwners()->sync($ownerIds);

            foreach (['ar', 'en', 'fr'] as $lang) {
                $nameKey = 'name_' . $lang;

                $nameValue = $validated[$nameKey] ?? null;
                $translation = $subcategory->translations()->where('language', $lang)->first();

                if (empty($nameValue) && empty($translation)) {
                    continue;
                }

                if (!$translation) {
                    $translation = new SubcategoryTranslation([
                        'subcategory_id' => $subcategory->id,
                        'language' => $lang,
                    ]);
                }

                if (!empty($nameValue)) {
                    $translation->name = $nameValue;
                }

                $translation->image = $subcategory->image;

                if (!empty($translation->name)) {
                    $translation->save();
                }
            }

            DB::commit();

            return response()->json([
                'message' => 'Subcategory updated successfully',
                'subcategory' => $subcategory->load([
                    'businessType:id,type_name',
                    'businessOwners:id,business_name,business_type_id',
                    'translations:id,subcategory_id,language,name,image',
                ]),
            ]);
        } catch (\Throwable $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'Failed to update subcategory',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    public function destroy($id)
    {
        $subcategory = Subcategory::findOrFail($id);

        DB::beginTransaction();

        try {
            $subcategory->businessOwners()->detach();

            foreach ($subcategory->translations as $translation) {
                if (!empty($translation->image)) {
                    Storage::disk('public')->delete($translation->image);
                }
            }

            $subcategory->translations()->delete();

            if ($subcategory->image) {
                Storage::disk('public')->delete($subcategory->image);
            }

            $subcategory->delete();

            DB::commit();

            return response()->json(['message' => 'Subcategory deleted successfully']);
        } catch (\Throwable $e) {
            DB::rollBack();

            return response()->json([
                'message' => 'Failed to delete subcategory',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    protected function validateOwnersBelongToType(array $ownerIds, int $businessTypeId): void
    {
        if (empty($ownerIds)) {
            return;
        }

        $invalidCount = Business_Owner::query()
            ->whereIn('id', $ownerIds)
            ->where('business_type_id', '!=', $businessTypeId)
            ->count();

        if ($invalidCount > 0) {
            abort(response()->json([
                'message' => 'One or more selected owners do not belong to the selected business type.',
            ], 422));
        }
    }
}