<?php

namespace App\Http\Controllers;

use App\Models\Business_Owner;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Hash;
use Carbon\Carbon;


class BusinessOwnerController extends Controller
{
        // ✅ GET ALL BUSINESS OWNERS with there statistic and categories

public function index()
{
    $today = Carbon::today();
    $now = Carbon::now();
    $startOfWeek = $now->copy()->startOfWeek();
    $startOfMonth = $now->copy()->startOfMonth();

    $owners = Business_Owner::with([
        'user:id,name,number_phone',
        'businessType:id,type_name',
        'categories:id,name'
    ])
    ->select(
        'business_owners.id',
        'business_owners.business_name',
        'business_owners.description',
        'business_owners.avatar',
        'business_owners.cover_image',
        'business_owners.location',
        'business_owners.opening_time',
        'business_owners.closing_time',
        'business_owners.avg_rating',
        'business_owners.is_active',
        'business_owners.business_type_id',
        'business_owners.user_id',
        'business_owners.is_available'
    )
    ->addSelect([

        // ✅ TOTAL ORDERS
        'total_orders' => DB::table('order_items')
            ->whereColumn('order_items.business_owner_id', 'business_owners.id')
            ->selectRaw('COUNT(DISTINCT order_id)'),


        // ✅ TOTAL EARNINGS
        'total_earnings' => DB::table('order_items')
            ->join('products', 'order_items.product_id', '=', 'products.id')
            ->whereColumn('order_items.business_owner_id', 'business_owners.id')
            ->selectRaw('COALESCE(SUM(order_items.quantity * order_items.price),0)'),


        // ✅ TODAY ORDERS
        'today_orders' => DB::table('order_items')
            ->join('orders', 'order_items.order_id', '=', 'orders.id')
            ->whereColumn('order_items.business_owner_id', 'business_owners.id')
            ->whereDate('orders.created_at', $today)
            ->selectRaw('COUNT(DISTINCT orders.id)'),


        // ✅ WEEK ORDERS
        'week_orders' => DB::table('order_items')
            ->join('orders', 'order_items.order_id', '=', 'orders.id')
            ->whereColumn('order_items.business_owner_id', 'business_owners.id')
            ->whereBetween('orders.created_at', [$startOfWeek, $now])
            ->selectRaw('COUNT(DISTINCT orders.id)'),


        // ✅ MONTH ORDERS
        'month_orders' => DB::table('order_items')
            ->join('orders', 'order_items.order_id', '=', 'orders.id')
            ->whereColumn('order_items.business_owner_id', 'business_owners.id')
            ->whereBetween('orders.created_at', [$startOfMonth, $now])
            ->selectRaw('COUNT(DISTINCT orders.id)'),
    ])
    ->get()
    ->map(function ($owner) {
        return [
            'id' => $owner->id,
            'business_name' => $owner->business_name,
            'description' => $owner->description,
            'avatar' => $owner->avatar,
            'cover_image' => $owner->cover_image,
            'location' => $owner->location,
            'opening_time' => $owner->opening_time,
            'closing_time' => $owner->closing_time,
            'avg_rating' => $owner->avg_rating,
            'is_active' => $owner->is_active,
            'is_available' => $owner->is_available,
            'owner_name' => $owner->user->name ?? null,
            'phone' => $owner->user->number_phone ?? null,
            'type_name' => $owner->businessType->type_name ?? 'N/A',
            'categories' => $owner->categories->map(function($cat) {
                return [
                    'id' => $cat->id,
                    'category_name' => $cat->name,
                ];
            }),
            'total_orders' => (int) ($owner->total_orders ?? 0),
            'total_earnings' => round($owner->total_earnings ?? 0, 2),
            'today_orders' => (int) ($owner->today_orders ?? 0),
            'week_orders' => (int) ($owner->week_orders ?? 0),
            'month_orders' => (int) ($owner->month_orders ?? 0),
        ];
    });

    return response()->json($owners);
}


    // ✅ GET SINGLE BUSINESS OWNER
    public function show($id)
    {
        try {
            $owner = Business_Owner::with(['user', 'categories'])->findOrFail($id);
            
            $response = [
                'id' => $owner->id,
                'user_id' => $owner->user_id,
                'business_name' => $owner->business_name,
                'description' => $owner->description,
                'location' => $owner->location,
                'opening_time' => $owner->opening_time,
                'closing_time' => $owner->closing_time,
                'avg_rating' => $owner->avg_rating,
                'avatar' => $owner->avatar ? asset('storage/' . $owner->avatar) : null,
                'cover_image' => $owner->cover_image ? asset('storage/' . $owner->cover_image) : null,
                'business_type_id' => $owner->business_type_id,
                'is_active' => $owner->is_active,
                'owner_name' => $owner->user->name,
                'phone' => $owner->user->number_phone,
                'categories' => $owner->categories,
            ];

            return response()->json($response);
        } catch (\Exception $e) {
            return response()->json([
                'message' => 'Business owner not found',
                'error' => $e->getMessage()
            ], 404);
        }
    }

   // ✅ STORE NEW BUSINESS OWNER
    public function store(Request $request)
    {
        $validated = $request->validate([
            'name' => 'required|string|max:255',
            'number_phone' => 'required|string|unique:users,number_phone',
            'business_name' => 'required|string|max:255',
            'avatar' => 'nullable|image|mimes:jpeg,png,jpg,gif,webp|max:2048',
            'cover_image' => 'nullable|image|mimes:jpeg,png,jpg,gif,webp|max:2048',
            'description' => 'nullable|string',
            'location' => 'nullable|string|max:255',
            'opening_time' => 'nullable|string|max:10',
            'closing_time' => 'nullable|string|max:10',
            'avg_rating' => 'nullable|numeric|min:0|max:5',
            'is_active' => 'nullable|boolean',
            'business_type_id' => 'nullable|integer|exists:business_types,id',
            'category_ids' => 'nullable|array',
            'category_ids.*' => 'exists:categories,id',
        ]);

        DB::beginTransaction();

        try {
            // Handle file uploads
            $avatarPath = null;
            $coverPath = null;

            if ($request->hasFile('avatar')) {
                $avatarPath = $request->file('avatar')->store('avatars', 'public');
            }

            if ($request->hasFile('cover_image')) {
                $coverPath = $request->file('cover_image')->store('covers', 'public');
            }

            // Create User
            $user = User::create([
                'name' => $validated['name'],
                'number_phone' => $validated['number_phone'],
                'password' => Hash::make('111111111'), // Default password
                'role_id' => 2, // Business Owner role
                'status' => 'approved',
                'number_phone_verified_at' => now(),
            ]);

            // Create Business Owner
            $owner = Business_Owner::create([
                'user_id' => $user->id,
                'business_name' => $validated['business_name'],
                'description' => $validated['description'] ?? null,
                'location' => $validated['location'] ?? null,
                'opening_time' => $validated['opening_time'] ?? null,
                'closing_time' => $validated['closing_time'] ?? null,
                'avg_rating' => $validated['avg_rating'] ?? 0,
                'avatar' => $avatarPath,
                'cover_image' => $coverPath,
                'business_type_id' => $validated['business_type_id'] ?? null , // Default business type
                'is_active' => $validated['is_active'] ?? true,
            ]);

            // Attach categories
            if (!empty($validated['category_ids'])) {
                $owner->categories()->sync($validated['category_ids']);
            }

            DB::commit();

            return response()->json([
                'message' => 'Business Owner created successfully!',
                'owner' => $owner->load(['user', 'categories']),
            ], 201);

        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json([
                'message' => 'Failed to create business owner',
                'error' => $e->getMessage(),
            ], 500);
        }
    }
    

 // ✅ UPDATE BUSINESS OWNER
    public function update(Request $request, $id)
    {
        $owner = Business_Owner::with(['user', 'categories'])->findOrFail($id);
        $user = $owner->user;

        // Apply the same logic as your category update
        if ($request->has('category_ids') && empty($request->category_ids)) {
            $request->merge(['category_ids' => []]);
        }

        $validated = $request->validate([
            'name' => 'sometimes|string|max:255',
            'number_phone' => 'sometimes|string|unique:users,number_phone,' . $user->id,
            'business_name' => 'sometimes|string|max:255',
            'avatar' => 'nullable|image|mimes:jpeg,png,jpg,gif,webp|max:2048',
            'cover_image' => 'nullable|image|mimes:jpeg,png,jpg,gif,webp|max:2048',
            'description' => 'sometimes|string',
            'location' => 'sometimes|string|max:255',
            'opening_time' => 'sometimes|string|max:10',
            'closing_time' => 'sometimes|string|max:10',
            'avg_rating' => 'sometimes|numeric|min:0|max:5',
            'business_type_id' => 'sometimes|exists:business_types,id',
            'is_active' => 'sometimes|boolean',
            'category_ids' => 'nullable|array',
            'category_ids.*' => 'exists:categories,id',
        ]);

        DB::beginTransaction();

        try {
            // Handle avatar upload
            if ($request->hasFile('avatar')) {
                // Delete old avatar if exists
                if ($owner->avatar && Storage::disk('public')->exists($owner->avatar)) {
                    Storage::disk('public')->delete($owner->avatar);
                }
                $owner->avatar = $request->file('avatar')->store('avatars', 'public');
            }

            // Handle cover upload
            if ($request->hasFile('cover_image')) {
                // Delete old cover if exists
                if ($owner->cover_image && Storage::disk('public')->exists($owner->cover_image)) {
                    Storage::disk('public')->delete($owner->cover_image);
                }
                $owner->cover_image = $request->file('cover_image')->store('covers', 'public');
            }

            // Update user info
            if ($request->has('name')) {
                $user->name = $validated['name'];
            }
            if ($request->has('number_phone')) {
                $user->number_phone = $validated['number_phone'];
            }
            $user->save();

            // Update business owner info
            $owner->business_name = $validated['business_name'] ?? $owner->business_name;
            $owner->description = $validated['description'] ?? $owner->description;
            $owner->location = $validated['location'] ?? $owner->location;
            $owner->opening_time = $validated['opening_time'] ?? $owner->opening_time;
            $owner->closing_time = $validated['closing_time'] ?? $owner->closing_time;
            $owner->avg_rating = $validated['avg_rating'] ?? $owner->avg_rating;
            $owner->business_type_id = $validated['business_type_id'] ?? $owner->business_type_id;
            $owner->is_active = $validated['is_active'] ?? $owner->is_active;
            $owner->save();

            // Sync categories - same logic as your category update 
            $owner->categories()->sync($request->category_ids);

            DB::commit();

            return response()->json([
                'message' => 'Business Owner updated successfully!',
                'owner' => $owner->load(['user', 'categories']),
            ], 200);

        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json([
                'message' => 'Failed to update business owner',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    // ✅ TOGGLE ACTIVE STATUS
    public function toggleStatus($id)
    {
        try {
            $owner = Business_Owner::findOrFail($id);
            $owner->is_active = !$owner->is_active;
            $owner->save();

            return response()->json([
                'message' => 'Status updated successfully',
                'is_active' => $owner->is_active,
            ]);
        } catch (\Exception $e) {
            return response()->json([
                'message' => 'Failed to toggle status',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    // ✅ TOGGLE AVAILABLE STATUS
        public function toggleAvailable($id)
    {
        try {
            $owner = Business_Owner::findOrFail($id);
            $owner->is_available = !$owner->is_available;
            $owner->save();

            return response()->json([
                'message' => 'Status updated successfully',
                'is_available' => $owner->is_available,
            ]);
        } catch (\Exception $e) {
            return response()->json([
                'message' => 'Failed to toggle status',
                'error' => $e->getMessage(),
            ], 500);
        }
    }

    // ✅ DELETE BUSINESS OWNER
    public function destroy($id)
    {
        DB::beginTransaction();
         
        try {
            $owner = Business_Owner::with('user')->findOrFail($id);
            $user = $owner->user;

            // Delete associated files
            if ($owner->avatar && Storage::disk('public')->exists($owner->avatar)) {
                Storage::disk('public')->delete($owner->avatar);
            }
            if ($owner->cover_image && Storage::disk('public')->exists($owner->cover_image)) {
                Storage::disk('public')->delete($owner->cover_image);
            }

            // Detach categories
            $owner->categories()->detach();

            // Delete business owner and user
            $owner->delete();
            $user->delete();

            DB::commit();

            return response()->json([
                'message' => 'Business Owner deleted successfully',
            ]);

        } catch (\Exception $e) {
            DB::rollBack();
            return response()->json([
                'message' => 'Failed to delete business owner',
                'error' => $e->getMessage(),
            ], 500);
        }
    }
}