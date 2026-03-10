import 'dart:convert';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:shared_preferences/shared_preferences.dart';


class LocationStorage {
  static const String _currentLocationKey = 'current_location';
  static const String _savedAddressesKey = 'saved_addresses';
  static const String _recentLocationsKey = 'recent_locations';

  // Save current location
  Future<void> saveCurrentLocation(LocationModel location) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_currentLocationKey, location.toJsonString());
  }

  // Get current location
  Future<LocationModel?> getCurrentLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_currentLocationKey);
      if (jsonString == null) return null;
      return LocationModel.fromJsonString(jsonString);
    } catch (e) {
      return null;
    }
  }

  // Save address
  Future<void> saveAddress(SavedAddressModel address) async {
    final prefs = await SharedPreferences.getInstance();
    final addresses = await getSavedAddresses();
    
    // Remove existing if same id
    addresses.removeWhere((a) => a.id == address.id);
    
    // Add new
    addresses.add(address);
    
    // Save
    final jsonList = addresses.map((a) => a.toJson()).toList();
    await prefs.setString(_savedAddressesKey, jsonEncode(jsonList));
  }

  // Get saved addresses
  Future<List<SavedAddressModel>> getSavedAddresses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_savedAddressesKey);
      if (jsonString == null) return [];
      
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => SavedAddressModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  // Delete address
  Future<void> deleteAddress(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final addresses = await getSavedAddresses();
    addresses.removeWhere((a) => a.id == id);
    
    final jsonList = addresses.map((a) => a.toJson()).toList();
    await prefs.setString(_savedAddressesKey, jsonEncode(jsonList));
  }

  // Save to recent locations
  Future<void> addToRecentLocations(LocationModel location) async {
    final prefs = await SharedPreferences.getInstance();
    final recent = await getRecentLocations();
    
    // Remove if exists
    recent.removeWhere((l) => l == location);
    
    // Add to beginning
    recent.insert(0, location);
    
    // Keep only last 10
    if (recent.length > 10) {
      recent.removeRange(10, recent.length);
    }
    
    // Save
    final jsonList = recent.map((l) => l.toJson()).toList();
    await prefs.setString(_recentLocationsKey, jsonEncode(jsonList));
  }

  // Get recent locations
  Future<List<LocationModel>> getRecentLocations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_recentLocationsKey);
      if (jsonString == null) return [];
      
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => LocationModel.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  // Clear all
  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentLocationKey);
    await prefs.remove(_savedAddressesKey);
    await prefs.remove(_recentLocationsKey);
  }
}