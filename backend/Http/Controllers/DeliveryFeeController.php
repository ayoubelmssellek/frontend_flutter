<?php

namespace App\Http\Controllers;

use App\Http\Controllers\Controller;
use App\Models\DeliveryFee;
use Illuminate\Http\Request;

class DeliveryFeeController extends Controller
{
    /**
     * Get delivery fees (For App)
     */
    public function index()
    {
        $fees = DeliveryFee::first();

        if (!$fees) {
            return response()->json([
                'success' => false,
                'message' => 'Delivery fees not configured'
            ], 404);
        }

        return response()->json([
            'success' => true,
            'data' => $fees
        ]);
    }

    // get for admin dashboard
    public function getFeesForAdmin()
    {
        $fees = DeliveryFee::first();

        if (!$fees) {
            return response()->json([
                'success' => false,
                'message' => 'Delivery fees not configured'
            ], 404);
        }

        return response()->json([
            'success' => true,
            'data' => $fees
        ]);
    }

    // store and update in the same function because there is only one row in the table

    /**
     * Update delivery fees (For Admin Dashboard)
     */
    public function update(Request $request)
    {
        $request->validate([
            'base_delivery_fee' => 'required|numeric|min:0',
            'additional_shop_fee' => 'required|numeric|min:0',
            'service_fee' => 'required|numeric|min:0',
        ]);

        $fees = DeliveryFee::first();

        if (!$fees) {
            $fees = DeliveryFee::create($request->all());
        } else {
            $fees->update($request->all());
        }

        return response()->json([
            'success' => true,
            'message' => 'Delivery fees updated successfully',
            'data' => $fees
        ]);
    }
}
