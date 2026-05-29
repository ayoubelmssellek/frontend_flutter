<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;
use App\Models\User;
use App\Models\Delivery_Driver;
use App\Models\Business_Owner;
use Carbon\Carbon;
use App\Models\Client;
use App\Models\Order;
use App\Models\DeliveryFee;
use Illuminate\Support\Facades\DB;



class SuperAdminController extends Controller
{

    public function add_business_type(Request $request)
    {
        $request->validate([
            'type_name' => 'required|string|unique:business_types,type_name',
            'type_image' => 'nullable|image|max:2048,jpg,png,jpeg',
        ]);

        $businessType = new \App\Models\Business_Type();
        $businessType->type_name = $request->type_name;

        if ($request->hasFile('type_image')) {
            $imagePath = $request->file('type_image')->store('business_types', 'public');
            $businessType->type_image = $imagePath;
        }

        $businessType->save();

        return response()->json(['message' => 'تم إضافة نوع النشاط التجاري بنجاح', 'business_type' => $businessType], 201);
    }

    public function getBusinessTypes()
    {
        $businessTypes = \App\Models\Business_Type::all();
        return response()->json($businessTypes);
    }

    public function updateBusinessType(Request $request, $id)
    {
        $businessType = \App\Models\Business_Type::find($id);

        if (!$businessType) {
            return response()->json(['message' => 'نوع النشاط التجاري غير موجود'], 404);
        }

        $request->validate([
            'type_name' => 'required|string|unique:business_types,type_name,' . $id,
            'type_image' => 'nullable|image|mimes:jpg,png,jpeg|max:2048',
        ]);

        $businessType->type_name = $request->type_name;

        if ($request->hasFile('type_image')){
            $imagePath = $request->file('type_image')->store('business_types', 'public');
            $businessType->type_image = $imagePath;
        }

        $businessType->save();

        return response()->json(['message' => 'تم تحديث نوع النشاط التجاري بنجاح', 'business_type' => $businessType]);
    }

    public function deleteBusinessType($id)
    {
        $businessType = \App\Models\Business_Type::find($id);

        if (!$businessType) {
            return response()->json(['message' => 'نوع النشاط التجاري غير موجود'], 404);
        }

        $businessType->delete();

        return response()->json(['message' => 'تم حذف نوع النشاط التجاري بنجاح']);
    }

    /**
     * 👥 عرض جميع المستخدمين
     */
    public function allUsers()
    {
        $users = User::whereNotIn('role_id', [4, 5])->get();
        
        return response()->json($users);

    }

    /**
     * 🗑 حذف مستخدم
     */
    public function deleteUser($id)
    {
        $user = User::find($id);

        if (!$user) {
            return response()->json(['message' => 'المستخدم غير موجود'], 404);
        }

        $user->delete();

        return response()->json(['message' => 'تم حذف المستخدم بنجاح']);
    }

    /**
     * ✏ تحديث كلمة مرور المستخدم بواسطة رقم الهاتف + الدور
     */
    public function updateUserByPhoneAndRole(Request $request)
    {
        $validated = $request->validate([
            'phone' => 'required|string',
            'role_id' => 'required|integer|exists:roles,id',
            'new_password' => 'required|string|min:6',
        ]);

        $user = User::where('number_phone', $validated['phone'])
            ->where('role_id', (int) $validated['role_id'])
            ->first();

        if (!$user) {
            return response()->json(['message' => 'المستخدم غير موجود'], 404);
        }

        $user->password = $validated['new_password'];
        $user->save();

        return response()->json([
            'message' => 'تم تحديث كلمة مرور المستخدم بنجاح',
            'user' => $user,
        ]);
    }

    /**
     * ⚙ تغيير حالة المستخدم (toggle between approved and banned)
     */
    public function toggleUserStatus($id)
    {
        $user = User::find($id);

        if (!$user) {
            return response()->json(['message' => 'المستخدم غير موجود'], 404);
        }

        // Toggle between approved and banned
        if ($user->status === 'approved') {
            $user->status = 'banned';
        } else if ($user->status === 'banned') {
            $user->status = 'approved';
        } else {
            // If status is pending, unverified, or rejected, set to approved
            $user->status = 'approved';
        }

        $user->save();

        return response()->json([
            'message' => $user->status === 'approved' 
                ? 'تم تفعيل المستخدم بنجاح'
                : 'تم حظر المستخدم بنجاح',
            'user' => $user
        ]);
    }

     // get business owners with their statistics of orders and earnings

        // ✅ GET ALL BUSINESS OWNERS with there statistic and categories

    public function getBusinessOwnersWithStats()
    {
        $today = Carbon::today();
        $startOfWeek = Carbon::now()->startOfWeek();
        $startOfMonth = Carbon::now()->startOfMonth();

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
            // total orders
            'total_orders' => DB::table('order_items')
                ->join('business_owner_product', 'order_items.product_id', '=', 'business_owner_product.product_id')
                ->whereColumn('business_owner_product.business_owner_id', 'business_owners.id')
                ->selectRaw('COUNT(DISTINCT order_items.order_id)')
                ->limit(1),

            // total earnings
            'total_earnings' => DB::table('order_items')
                ->join('business_owner_product', 'order_items.product_id', '=', 'business_owner_product.product_id')
                ->join('products', 'order_items.product_id', '=', 'products.id')
                ->whereColumn('business_owner_product.business_owner_id', 'business_owners.id')
                ->selectRaw('COALESCE(SUM(order_items.quantity * order_items.price),0)')
                ->limit(1),

            // today's orders
            'today_orders' => DB::table('order_items')
                ->join('orders', 'order_items.order_id', '=', 'orders.id')
                ->join('business_owner_product', 'order_items.product_id', '=', 'business_owner_product.product_id')
                ->whereColumn('business_owner_product.business_owner_id', 'business_owners.id')
                ->whereDate('orders.created_at', $today)
                ->selectRaw('COUNT(DISTINCT orders.id)')
                ->limit(1),

            // week orders
            'week_orders' => DB::table('order_items')
                ->join('orders', 'order_items.order_id', '=', 'orders.id')
                ->join('business_owner_product', 'order_items.product_id', '=', 'business_owner_product.product_id')
                ->whereColumn('business_owner_product.business_owner_id', 'business_owners.id')
                ->whereBetween('orders.created_at', [$startOfWeek, Carbon::now()])
                ->selectRaw('COUNT(DISTINCT orders.id)')
                ->limit(1),

            // month orders
            'month_orders' => DB::table('order_items')
                ->join('orders', 'order_items.order_id', '=', 'orders.id')
                ->join('business_owner_product', 'order_items.product_id', '=', 'business_owner_product.product_id')
                ->whereColumn('business_owner_product.business_owner_id', 'business_owners.id')
                ->whereBetween('orders.created_at', [$startOfMonth, Carbon::now()])
                ->selectRaw('COUNT(DISTINCT orders.id)')
                ->limit(1),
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
                'type_name' => $owner->businessType->type_name ?? 'N/A', // <-- returns type_name or N/A if missing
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

    // get client with their numbers of orders in (day , week , month) && total (verified client , unverified client , banned client)
    public function allClientsWithOrderStats(Request $request)
    {
        $today = Carbon::today();
        $weekStart = Carbon::now()->startOfWeek();
        $monthStart = Carbon::now()->startOfMonth();
        $search = trim((string) $request->query('search', ''));
        $perPage = (int) $request->query('per_page', 10);
        $perPage = max(1, min($perPage, 100));

        $verifiedClients = Client::whereHas('user', function ($query) {
            $query->whereNotNull('number_phone_verified_at')
                  ->where('status', 'approved');
        })->count();
        $unverifiedClients = Client::whereHas('user', function ($query) {
            $query->whereNull('number_phone_verified_at')
                  ->where('status', 'unverified');
        })->count();
        $bannedClients = Client::whereHas('user', function ($query) {
            $query->where('status', 'banned');
        })->count();

        $clientsQuery = Client::query()
            ->with('user:id,name,number_phone,status')
            ->withCount([
                'orders as total_orders',
                'orders as orders_today' => function ($q) use ($today) {
                    $q->whereBetween('created_at', [$today->clone()->startOfDay(), $today->clone()->endOfDay()]);
                },
                'orders as orders_week' => function ($q) use ($weekStart) {
                    $q->where('created_at', '>=', $weekStart);
                },
                'orders as orders_month' => function ($q) use ($monthStart) {
                    $q->where('created_at', '>=', $monthStart);
                },
            ])
            ->when($search !== '', function ($query) use ($search) {
                $query->whereHas('user', function ($userQuery) use ($search) {
                    $userQuery->where('name', 'LIKE', '%' . $search . '%')
                        ->orWhere('number_phone', 'LIKE', '%' . $search . '%');
                });
            })
            ->orderByDesc('total_orders')
            ->orderBy('id');

        $clientsPaginator = $clientsQuery->paginate($perPage);

        $clients = collect($clientsPaginator->items())->map(function ($client) {
            return [
                'id' => $client->id,
                'name' => $client->user->name ?? null,
                'number_phone' => $client->user->number_phone ?? null,
                'status' => $client->user->status ?? null,
                'total_orders' => (int) ($client->total_orders ?? 0),
                'orders_today' => (int) ($client->orders_today ?? 0),
                'orders_week' => (int) ($client->orders_week ?? 0),
                'orders_month' => (int) ($client->orders_month ?? 0),
            ];
        })->values();

        return response()->json([
            'verified_clients' => $verifiedClients,
            'unverified_clients' => $unverifiedClients,
            'banned_clients' => $bannedClients,
            'clients' => $clients,
            'pagination' => [
                'current_page' => $clientsPaginator->currentPage(),
                'last_page' => $clientsPaginator->lastPage(),
                'per_page' => $clientsPaginator->perPage(),
                'total' => $clientsPaginator->total(),
            ],
        ]);
    }



public function allDeliveryDrivers()
{
    $today = Carbon::today();
    $weekStart = Carbon::now()->startOfWeek();
    $monthStart = Carbon::now()->startOfMonth();

    $drivers = User::whereIn('role_id', [3,4])
        ->with(['deliveryDriver.orders', 'deliveryDriver.reviews'])
        ->get()
        ->map(function ($driver) use ($today, $weekStart, $monthStart) {
            $deliveryDriver = $driver->deliveryDriver;

            $orders = $deliveryDriver ? $deliveryDriver->orders : collect();
            $reviews = $deliveryDriver ? $deliveryDriver->reviews : collect();

            $acceptedToday = $orders->where('status', 'delivered')
                ->whereBetween('updated_at', [$today->clone()->startOfDay(), $today->clone()->endOfDay()])
                ->count();

            $acceptedWeek = $orders->where('status', 'delivered')
                ->where('updated_at', '>=', $weekStart)
                ->count();

            $acceptedMonth = $orders->where('status', 'delivered')
                ->where('updated_at', '>=', $monthStart)
                ->count();

            return [
                'id' => $driver->id,
                'name' => $driver->name,
                'number_phone' => $driver->number_phone,
                'status' => $driver->status,
                'delivery_driver_id' => optional($deliveryDriver)->id,
                'is_active' => optional($deliveryDriver)->is_active,
                'avatar' => optional($deliveryDriver)->avatar,
                'reviews_avg' => $reviews->pluck('rating')->avg() ?? 0,
                'reviews_comments' => $reviews->map(fn($review) => [
                    'rating' => $review->rating,
                    'comment' => $review->comment,
                ]),
                'created_at' => $driver->created_at,
                'accepted_today' => $acceptedToday,
                'accepted_week' => $acceptedWeek,
                'accepted_month' => $acceptedMonth,
            ];
        });

    return response()->json($drivers);
   }

 
// get dashboard statistics
   public function dashboardStats()
   {
        $now   = Carbon::now();
        $today = $now->copy()->startOfDay();
        $weekStart  = $now->copy()->startOfWeek();
        $monthStart = $now->copy()->startOfMonth();

        $totalUsers          = User::whereNotIn('role_id', [4, 5])->count();
        $totalBusinessOwners = Business_Owner::count();
        $totalDeliveryDrivers = Delivery_Driver::count();
        $totalClients        = Client::count();

        // Orders counts
        $ordersToday = Order::whereDate('created_at', $today)->count();
        $ordersWeek  = Order::where('created_at', '>=', $weekStart)->count();
        $ordersMonth = Order::where('created_at', '>=', $monthStart)->count();
        $ordersTotal = Order::count();

        // Delivered orders revenue
        $revenueToday = Order::where('status', 'delivered')
            ->whereDate('created_at', $today)
            ->sum('total_price');
        $revenueWeek  = Order::where('status', 'delivered')
            ->where('created_at', '>=', $weekStart)
            ->sum('total_price');
        $revenueMonth = Order::where('status', 'delivered')
            ->where('created_at', '>=', $monthStart)
            ->sum('total_price');
        $revenueTotal = Order::where('status', 'delivered')->sum('total_price');

        // Delivery rate (delivered / total orders)
        $deliveredTotal   = Order::where('status', 'delivered')->count();
        $cancelledTotal   = Order::where('status', 'cancelled')->count();
        $deliveryRate     = $ordersTotal > 0 ? round(($deliveredTotal / $ordersTotal) * 100, 1) : 0;
        $cancellationRate = $ordersTotal > 0 ? round(($cancelledTotal / $ordersTotal) * 100, 1) : 0;

        // New clients today
        $newClientsToday = Client::whereHas('user', function ($q) use ($today) {
            $q->whereDate('created_at', $today);
        })->count();

        return response()->json([
            'total_users'          => $totalUsers,
            'total_business_owners'=> $totalBusinessOwners,
            'total_delivery_drivers' => $totalDeliveryDrivers,
            'total_clients'        => $totalClients,

            'orders_today'  => $ordersToday,
            'orders_week'   => $ordersWeek,
            'orders_month'  => $ordersMonth,
            'orders_total'  => $ordersTotal,

            'revenue_today' => round($revenueToday, 2),
            'revenue_week'  => round($revenueWeek, 2),
            'revenue_month' => round($revenueMonth, 2),
            'revenue_total' => round($revenueTotal, 2),

            'delivery_rate'     => $deliveryRate,
            'cancellation_rate' => $cancellationRate,
            'new_clients_today' => $newClientsToday,
        ]);
   }

    /**
     * 📈 Last 30 days: daily revenue + order count
     */
    public function dashboardRevenueChart()
    {
        $days = collect();
        for ($i = 29; $i >= 0; $i--) {
            $date = Carbon::now()->subDays($i)->format('Y-m-d');
            $days->push($date);
        }

        $deliveredByDay = Order::where('status', 'delivered')
            ->where('created_at', '>=', Carbon::now()->subDays(29)->startOfDay())
            ->selectRaw('DATE(created_at) as date, SUM(total_price) as revenue, COUNT(*) as delivered')
            ->groupBy('date')
            ->get()
            ->keyBy('date');

        $allOrdersByDay = Order::where('created_at', '>=', Carbon::now()->subDays(29)->startOfDay())
            ->selectRaw('DATE(created_at) as date, COUNT(*) as total')
            ->groupBy('date')
            ->pluck('total', 'date');

        $chart = $days->map(function ($date) use ($deliveredByDay, $allOrdersByDay) {
            $d = $deliveredByDay[$date] ?? null;
            return [
                'date'    => $date,
                'revenue' => $d ? round($d->revenue, 2) : 0,
                'orders'  => $allOrdersByDay[$date] ?? 0,
            ];
        });

        return response()->json($chart);
    }

    /**
     * 🏆 Top 5 drivers by earnings this month
     */
    public function dashboardTopDrivers()
    {
        $monthStart = Carbon::now()->startOfMonth();

        $fees = DeliveryFee::first();
        $baseDeliveryFee = (float) ($fees->base_delivery_fee ?? 0);
        $additionalShopFee = (float) ($fees->additional_shop_fee ?? 0);
        $serviceFee = (float) ($fees->service_fee ?? 0);

        $drivers = Delivery_Driver::with('user:id,name,number_phone')
            ->withCount([
                'orders as delivered_count' => fn($q) => $q->where('status', 'delivered')
                    ->where('orders.created_at', '>=', $monthStart),
            ])
            ->get()
            ->map(function ($driver) use ($monthStart, $baseDeliveryFee, $additionalShopFee, $serviceFee) {
                $orders = Order::where('delivery_driver_id', $driver->id)
                    ->where('status', 'delivered')
                    ->where('created_at', '>=', $monthStart)
                    ->with(['items:id,order_id,business_owner_id'])
                    ->get(['id', 'delivery_fee', 'service_fee', 'pricing_meta']);

                $earnings = $orders->sum(function ($o) use ($baseDeliveryFee, $additionalShopFee, $serviceFee) {
                    return $this->calculateDriverOrderEarnings($o, $baseDeliveryFee, $additionalShopFee, $serviceFee);
                });

                return [
                    'id'              => $driver->id,
                    'name'            => $driver->user->name ?? 'N/A',
                    'phone'           => $driver->user->number_phone ?? '',
                    'delivered_count' => $driver->delivered_count,
                    'earnings'        => round($earnings, 2),
                ];
            })
            ->sortByDesc('earnings')
            ->take(5)
            ->values();

        return response()->json($drivers);
    }

    /**
     * 🏪 Top 5 business owners by order count this month
     */
    public function dashboardTopOwners()
    {
        $monthStart = Carbon::now()->startOfMonth();

        $ownerIds = DB::table('order_items')
            ->where('created_at', '>=', $monthStart)
            ->whereNotNull('business_owner_id')
            ->select('business_owner_id', DB::raw('COUNT(DISTINCT order_id) as order_count'))
            ->groupBy('business_owner_id')
            ->orderByDesc('order_count')
            ->limit(5)
            ->get();

        $result = $ownerIds->map(function ($row) {
            $owner = Business_Owner::with('user:id,name')->find($row->business_owner_id);
            return [
                'id'          => $row->business_owner_id,
                'name'        => $owner->user->name ?? 'N/A',
                'business_name' => $owner->business_name ?? '',
                'order_count' => $row->order_count,
            ];
        });

        return response()->json($result);
    }

    /**
     * 🧾 Last 10 orders (recent activity)
     */
    public function dashboardRecentOrders()
    {
        $orders = Order::with([
            'client.user:id,name',
            'deliveryDriver.user:id,name',
        ])
        ->latest()
        ->limit(10)
        ->get()
        ->map(function ($o) {
            return [
                'id'          => $o->id,
                'client_name' => optional(optional($o->client)->user)->name ?? 'N/A',
                'driver_name' => optional(optional($o->deliveryDriver)->user)->name ?? 'Unassigned',
                'status'      => $o->status,
                'total_price' => $o->total_price,
                'created_at'  => $o->created_at?->toDateTimeString(),
            ];
        });

        return response()->json($orders);
    }

    /**
     * ✏ Update super admin own profile (name, phone, password)
     */
    public function updateSuperAdminProfile(Request $request)
    {
        $user = auth()->user();

        if (!$user || $user->role_id !== 5) {
            return response()->json(['message' => 'Unauthorized'], 403);
        }

        $request->validate([
            'name'         => 'sometimes|required|string|max:255',
            'number_phone' => 'sometimes|required|string|unique:users,number_phone,' . $user->id,
            'new_password' => 'sometimes|required|string|min:6',
        ]);

        if ($request->filled('name')) {
            $user->name = $request->name;
        }
        if ($request->filled('number_phone')) {
            $user->number_phone = $request->number_phone;
        }
        if ($request->filled('new_password')) {
            $user->password = $request->new_password;
        }

        $user->save();

        return response()->json([
            'message' => 'Profile updated successfully',
            'user'    => $user,
        ]);
    }

  
public function getParentWithChildsCategories()
{
    $categories = \App\Models\Category::with('childCategories') // only id and name
        ->whereDoesntHave('parentCategories')
        ->get()
        ->map(function ($cat) {
            return [
                'id' => $cat->id,
                'name' => $cat->name,
                'child_categories' => $cat->childCategories->map(function ($child) {
                    return [
                        'id' => $child->id,
                        'name' => $child->name
                    ];
                }),
            ];
        });

    return response()->json($categories);
}

// get orders info (client name , driver name , total price , status , created at)
public function getAllOrdersInfo()
{
    $fees = DeliveryFee::first();
    $baseDeliveryFee = (float) ($fees->base_delivery_fee ?? 0);
    $additionalShopFee = (float) ($fees->additional_shop_fee ?? 0);
    $serviceFee = (float) ($fees->service_fee ?? 0);

    $orders = Order::with([
            'client.user:id,name',
            'deliveryDriver.user:id,name',
            'cancellation',
            'items:id,order_id,business_owner_id',
        ])
         ->orderBy('created_at', 'desc')
        ->get()
        ->map(function ($order) use ($baseDeliveryFee, $additionalShopFee, $serviceFee) {
            $cancellation = $order->cancellation;
            $cancelledByType = null;
            $cancelledByName = null;

            if ($cancellation) {
                $cancelledByType = class_basename($cancellation->cancellable_type) === 'Delivery_Driver'
                    ? 'driver'
                    : (class_basename($cancellation->cancellable_type) === 'Client' ? 'client' : 'unknown');

                $cancellable = $cancellation->cancellable;
                if ($cancellable && method_exists($cancellable, 'user')) {
                    $cancellable->loadMissing('user:id,name');
                    $cancelledByName = $cancellable->user->name ?? null;
                }
            }

            $driverEarning = $order->status === 'delivered'
                ? $this->calculateDriverOrderEarnings($order, $baseDeliveryFee, $additionalShopFee, $serviceFee)
                : 0;

            return [
                'id' => $order->id,
                'client_name' => $order->client->user->name ?? null,
                'driver_name' => $order->deliveryDriver->user->name ?? null,
                'subtotal_price' => (float) ($order->subtotal_price ?? 0),
                'discount_amount' => (float) ($order->discount_amount ?? 0),
                'delivery_fee' => (float) ($order->delivery_fee ?? 0),
                'service_fee' => (float) ($order->service_fee ?? 0),
                'total_price' => (float) $order->total_price,
                'promo_code' => $order->pricing_meta['promo_code'] ?? null,
                'status' => $order->status,
                'created_at' => $order->created_at,
                'accepted_date' => $order->accepted_date,
                'delivered_at' => $order->status === 'delivered' ? $order->updated_at : null,
                'driver_earning' => round((float) $driverEarning, 2),
                'cancellation' => [
                    'cancelled_by_type' => $cancelledByType,
                    'cancelled_by_name' => $cancelledByName,
                    'reason' => $cancellation->reason ?? null,
                    'cancelled_at' => $cancellation->cancelled_at ?? null,
                ],
            ];
        });
    return response()->json($orders);
}

// Get single delivery driver stats (super-admin)
public function deliveryDriverStatsById($driverId)
{
    try {
        $driver = Delivery_Driver::with('user')
            ->where('user_id', $driverId)
            ->firstOrFail();

        $today = now()->startOfDay();
        $week = now()->startOfWeek();
        $month = now()->startOfMonth();
        $year = now()->startOfYear();

        $orders = Order::where('delivery_driver_id', $driver->id);
        $driverCancellations = $driver->orderCancellations();

        $fees = DeliveryFee::first();
        $baseDeliveryFee = (float) ($fees->base_delivery_fee ?? 0);
        $additionalShopFee = (float) ($fees->additional_shop_fee ?? 0);
        $serviceFee = (float) ($fees->service_fee ?? 0);

        $cancellationReasonsAllTime = (clone $driverCancellations)
            ->selectRaw("COALESCE(NULLIF(TRIM(reason), ''), 'No reason provided') as reason_label, COUNT(*) as reason_count")
            ->groupBy('reason_label')
            ->orderByDesc('reason_count')
            ->get()
            ->map(function ($row) {
                return [
                    'reason' => $row->reason_label,
                    'count' => (int) $row->reason_count,
                ];
            })
            ->values();

        $periodStarts = [
            'today' => $today,
            'this_week' => $week,
            'this_month' => $month,
            'this_year' => $year,
        ];

        $periodStats = collect($periodStarts)->mapWithKeys(function ($startAt, $periodKey) use ($orders, $driverCancellations, $baseDeliveryFee, $additionalShopFee, $serviceFee) {
            $acceptedOrders = (clone $orders)
                ->whereNotNull('accepted_date')
                ->where('accepted_date', '>=', $startAt)
                ->count();

            $deliveredOrdersCollection = (clone $orders)
                ->where('status', 'delivered')
                ->where('updated_at', '>=', $startAt)
                ->with(['items:id,order_id,business_owner_id'])
                ->get();

            $deliveredOrders = $deliveredOrdersCollection->count();

            $cancelledOrders = (clone $orders)
                ->where('status', 'cancelled')
                ->where('updated_at', '>=', $startAt)
                ->count();

            $cancelledByDriverQuery = (clone $driverCancellations)
                ->where('cancelled_at', '>=', $startAt);

            $cancelledByDriver = (clone $cancelledByDriverQuery)->count();

            $reasonBreakdown = (clone $cancelledByDriverQuery)
                ->selectRaw("COALESCE(NULLIF(TRIM(reason), ''), 'No reason provided') as reason_label, COUNT(*) as reason_count")
                ->groupBy('reason_label')
                ->orderByDesc('reason_count')
                ->get()
                ->map(function ($row) {
                    return [
                        'reason' => $row->reason_label,
                        'count' => (int) $row->reason_count,
                    ];
                })
                ->values();

            return [
                $periodKey => [
                    'accepted_orders' => $acceptedOrders,
                    'delivered_orders' => $deliveredOrders,
                    'cancelled_orders' => $cancelledOrders,
                    'earnings' => round((float) $deliveredOrdersCollection->sum(function ($order) use ($baseDeliveryFee, $additionalShopFee, $serviceFee) {
                        return $this->calculateDriverOrderEarnings($order, $baseDeliveryFee, $additionalShopFee, $serviceFee);
                    }), 2),
                    'cancelled_by_driver' => [
                        'count' => $cancelledByDriver,
                        'reasons' => $reasonBreakdown,
                    ],
                ],
            ];
        })->toArray();

        $deliveredOrdersAllTime = (clone $orders)
            ->where('status', 'delivered')
            ->with(['items:id,order_id,business_owner_id'])
            ->get();

        return response()->json([
            'success' => true,
            'data' => [
                'driver_id' => $driver->id,
                'driver_name' => $driver->user->name ?? null,
                'avatar' => $driver->avatar,
                'totals' => [
                    'accepted_orders' => (clone $orders)->whereNotNull('accepted_date')->count(),
                    'delivered_orders' => $deliveredOrdersAllTime->count(),
                    'cancelled_orders' => (clone $orders)->where('status', 'cancelled')->count(),
                    'earnings' => round((float) $deliveredOrdersAllTime->sum(function ($order) use ($baseDeliveryFee, $additionalShopFee, $serviceFee) {
                        return $this->calculateDriverOrderEarnings($order, $baseDeliveryFee, $additionalShopFee, $serviceFee);
                    }), 2),
                    'cancelled_by_driver' => [
                        'count' => (clone $driverCancellations)->count(),
                        'reasons' => $cancellationReasonsAllTime,
                    ],
                ],
                'today' => $periodStats['today'],
                'this_week' => $periodStats['this_week'],
                'this_month' => $periodStats['this_month'],
                'this_year' => $periodStats['this_year'],
            ],
        ]);
    } catch (\Illuminate\Database\Eloquent\ModelNotFoundException $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_not_found',
        ], 404);
    } catch (\Exception $e) {
        return response()->json([
            'success' => false,
            'error_key' => 'api.error_stats_failed',
        ], 500);
    }
}

private function calculateDriverOrderEarnings(Order $order, float $baseDeliveryFee, float $additionalShopFee, float $serviceFee): float
{
    $snapshotDeliveryFee = (float) ($order->delivery_fee ?? 0);
    $snapshotServiceFee = (float) ($order->service_fee ?? 0);

    if ($snapshotDeliveryFee > 0 || $snapshotServiceFee > 0) {
        return $snapshotDeliveryFee + $snapshotServiceFee;
    }

    $shopsCount = 0;

    if (is_array($order->pricing_meta) && isset($order->pricing_meta['shops_count'])) {
        $shopsCount = (int) $order->pricing_meta['shops_count'];
    }

    if ($shopsCount <= 0 && $order->relationLoaded('items')) {
        $shopsCount = $order->items
            ->pluck('business_owner_id')
            ->filter()
            ->unique()
            ->count();

        if ($shopsCount <= 0 && $order->items->count() > 0) {
            $shopsCount = 1;
        }
    }

    if ($shopsCount <= 0) {
        return 0.0;
    }

    $deliveryPart = $baseDeliveryFee;
    if ($shopsCount > 1) {
        $deliveryPart += ($shopsCount - 1) * $additionalShopFee;
    }

    return (float) ($deliveryPart + $serviceFee);
}

}