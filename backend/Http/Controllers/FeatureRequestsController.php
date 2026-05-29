<?php

namespace App\Http\Controllers;

use Illuminate\Http\Request;

class FeatureRequestsController extends Controller
{
    // add feature request methods here
    public function submitFeatureRequest(Request $request)
    {
        $request->validate([
            'description' => 'required|string',
        ]);
        $featureRequest = new \App\Models\FeatureRequest();
        $featureRequest->user_id = auth()->id();
        $featureRequest->description = $request->description;
        $featureRequest->save();
        return response()->json(['message_key' => 'api.success_request_submitted_successfully'], 201);
    }

    // get all feature requests
    public function getAllFeatureRequests()
    {
        $featureRequests = \App\Models\FeatureRequest::with('user')->get();
        return response()->json($featureRequests, 200);
    }
}