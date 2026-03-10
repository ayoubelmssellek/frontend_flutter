import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/place_prediction_model.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/services/location/google_places_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

// Colors
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class LocationSearchPage extends ConsumerStatefulWidget {
  const LocationSearchPage({super.key});

  @override
  ConsumerState<LocationSearchPage> createState() => _LocationSearchPageState();
}

class _LocationSearchPageState extends ConsumerState<LocationSearchPage> {
  final TextEditingController _searchController = TextEditingController();
  final GooglePlacesService _placesService = GooglePlacesService();
  
  List<PlacePrediction> _searchResults = [];
  List<String> _searchHistory = [];
  bool _isSearching = false;
  bool _showResults = false;

  @override
  void initState() {
    super.initState();
    _loadSearchHistory();
  }

  Future<void> _loadSearchHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList('location_search_history') ?? [];
      setState(() {
        _searchHistory = history.take(10).toList(); // Keep last 10
      });
    } catch (e) {
      // Handle error
    }
  }

  Future<void> _saveToHistory(String query) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Remove if already exists
      _searchHistory.remove(query);
      
      // Add to beginning
      _searchHistory.insert(0, query);
      
      // Keep only last 10
      if (_searchHistory.length > 10) {
        _searchHistory = _searchHistory.take(10).toList();
      }
      
      await prefs.setStringList('location_search_history', _searchHistory);
      
      setState(() {});
    } catch (e) {
      // Handle error
    }
  }

  Future<void> _clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('location_search_history');
      setState(() {
        _searchHistory = [];
      });
    } catch (e) {
      // Handle error
    }
  }

  Future<void> _removeFromHistory(String query) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _searchHistory.remove(query);
      await prefs.setStringList('location_search_history', _searchHistory);
      setState(() {});
    } catch (e) {
      // Handle error
    }
  }

  Future<void> _searchPlaces(String query) async {
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
        _showResults = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _showResults = true;
    });

    final results = await _placesService.searchPlaces(query);

    if (mounted) {
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    }
  }

  Future<void> _selectPlace(PlacePrediction prediction) async {
    // Save to history
    await _saveToHistory(prediction.description);
    
    // Get place details
    final location = await _placesService.getPlaceDetails(prediction.placeId);
    
    if (location != null && mounted) {
      Navigator.pop(context, location);
    }
  }

  Future<void> _selectFromHistory(String query) async {
    _searchController.text = query;
    await _searchPlaces(query);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        backgroundColor: white,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back, color: black),
        ),
        title: Container(
          height: 45,
          decoration: BoxDecoration(
            color: lightGrey,
            borderRadius: BorderRadius.circular(12),
          ),
          child: TextField(
            controller: _searchController,
            autofocus: true,
            decoration: InputDecoration(
              hintText: _tr('location_search.hint', 'ابحث عن موقع'),
              hintStyle: TextStyle(color: greyText, fontSize: 15),
              prefixIcon: Icon(Icons.search, color: greyText, size: 22),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _searchResults = [];
                          _showResults = false;
                        });
                      },
                      icon: Icon(Icons.clear, color: greyText, size: 20),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
            style: const TextStyle(fontSize: 15, color: black),
            onChanged: (value) {
              setState(() {});
              _searchPlaces(value);
            },
          ),
        ),
      ),
      body: _showResults ? _buildSearchResults() : _buildSearchHistory(),
    );
  }

  Widget _buildSearchResults() {
    if (_isSearching) {
      return const Center(
        child: CircularProgressIndicator(color: primaryYellow),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_off, size: 60, color: greyText.withOpacity(0.5)),
            const SizedBox(height: 16),
            Text(
              _tr('location_search.no_results', 'لا توجد نتائج'),
              style: const TextStyle(
                fontSize: 16,
                color: greyText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _searchResults.length,
      itemBuilder: (context, index) {
        final prediction = _searchResults[index];
        return _buildSearchResultItem(prediction);
      },
    );
  }

  Widget _buildSearchResultItem(PlacePrediction prediction) {
    return InkWell(
      onTap: () => _selectPlace(prediction),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: lightGrey, width: 1),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.location_on,
                color: primaryYellow,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    prediction.mainText,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: black,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    prediction.secondaryText,
                    style: const TextStyle(
                      fontSize: 13,
                      color: greyText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.north_west, color: greyText, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchHistory() {
    if (_searchHistory.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: lightGrey,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.history,
                size: 40,
                color: greyText.withOpacity(0.5),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _tr('location_search.no_history', 'لا يوجد سجل بحث'),
              style: const TextStyle(
                fontSize: 16,
                color: greyText,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _tr('location_search.search_to_save', 'ابحث عن مواقع لحفظها هنا'),
              style: const TextStyle(
                fontSize: 13,
                color: greyText,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _tr('location_search.recent', 'عمليات البحث الأخيرة'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: black,
                ),
              ),
              TextButton(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      title: Text(_tr('location_search.clear_history', 'مسح السجل؟')),
                      content: Text(
                        _tr('location_search.clear_confirm', 'هل تريد مسح سجل البحث؟'),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(_tr('common.cancel', 'إلغاء')),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          style: TextButton.styleFrom(foregroundColor: secondaryRed),
                          child: Text(_tr('location_search.clear', 'مسح')),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    await _clearHistory();
                  }
                },
                child: Text(
                  _tr('location_search.clear', 'مسح'),
                  style: const TextStyle(
                    fontSize: 14,
                    color: secondaryRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: _searchHistory.length,
            itemBuilder: (context, index) {
              final query = _searchHistory[index];
              return _buildHistoryItem(query);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryItem(String query) {
    return InkWell(
      onTap: () => _selectFromHistory(query),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: lightGrey, width: 1),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: lightGrey,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.history,
                color: greyText,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                query,
                style: const TextStyle(
                  fontSize: 14,
                  color: black,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              onPressed: () => _removeFromHistory(query),
              icon: const Icon(Icons.close, color: greyText, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: 36,
                minHeight: 36,
              ),
            ),
          ],
        ),
      ),
    );
  }
}