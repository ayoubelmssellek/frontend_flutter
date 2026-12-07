import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:food_app/config/api_config.dart';

class ImageHelper {
  static String get baseUrl {
    final uri = Uri.parse(baseApiUrl);
    final origin = '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
    return origin;
  }

  static String getImageUrl(String? imagePath) {
    if (imagePath == null || imagePath.isEmpty) {
      return '';
    }

    if (imagePath.startsWith('http')) {
      return imagePath;
    }

    String cleanPath = imagePath.startsWith('/')
        ? imagePath.substring(1)
        : imagePath;

    if (cleanPath.startsWith('storage/')) {
      return '$baseUrl/$cleanPath';
    }

    return '$baseUrl/storage/$cleanPath';
  }

  static bool isValidUrl(String? url) {
    return url != null && url.isNotEmpty && url.startsWith('http');
  }
}

class CustomNetworkImage extends StatelessWidget {
  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final String placeholder;
  final bool calmPlaceholder;
  final Widget Function(BuildContext, Object?, StackTrace?)? errorBuilder;

  const CustomNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholder = 'default',
    this.calmPlaceholder = false,
    this.errorBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final String fullUrl = ImageHelper.getImageUrl(imageUrl);

    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.zero,
      child: ImageHelper.isValidUrl(fullUrl)
          ? _buildNetworkImage(fullUrl)
          : _buildPlaceholderImage(),
    );
  }

  Widget _buildNetworkImage(String url) {
    return CachedNetworkImage(
      imageUrl: url,
      width: width,
      height: height,
      fit: fit,
      fadeInDuration: calmPlaceholder
          ? Duration.zero
          : const Duration(milliseconds: 300),
      fadeOutDuration: Duration.zero,
      placeholderFadeInDuration: Duration.zero,
      imageBuilder: (context, imageProvider) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          image: DecorationImage(
            image: imageProvider,
            fit: fit,
          ),
        ),
      ),
      // ✅ Show shimmer animation while downloading for first time
      placeholder: (context, url) => calmPlaceholder
          ? ColoredBox(
              color: Colors.white,
              child: SizedBox(width: width, height: height),
            )
          : _buildShimmerLoading(),
      errorWidget: (context, url, error) {
        if (errorBuilder != null) {
          return errorBuilder!(context, error, null);
        }
        return _buildPlaceholderImage();
      },
    );
  }

  Widget _buildShimmerLoading() {
    return Container(
      width: width,
      height: height,
      color: Colors.grey.shade200,
      child: _ShimmerWidget(width: width, height: height),
    );
  }

  Widget _buildPlaceholderImage() {
    return Container(
      width: width,
      height: height,
      color: Colors.grey.shade200,
      child: _getPlaceholderImage(),
    );
  }

  Widget _buildLoadingWidget() {
    return Container(
      width: width,
      height: height,
      color: Colors.grey.shade200,
      child: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }

  Widget _getPlaceholderImage() {
    String assetPath = 'assets/images/placeholder_cover.png';

    if (placeholder == 'avatar') {
      assetPath = 'assets/images/placeholder_avatar.png';
    }

    return Image.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) => _buildFallbackIcon(),
    );
  }

  Widget _buildFallbackIcon() {
    return Center(
      child: Icon(
        placeholder == 'avatar' ? Icons.person : Icons.store,
        size: 32,
        color: Colors.grey.shade400,
      ),
    );
  }
}

// ✅ Shimmer animation widget - shows while image downloads for first time
class _ShimmerWidget extends StatefulWidget {
  final double? width;
  final double? height;

  const _ShimmerWidget({this.width, this.height});

  @override
  State<_ShimmerWidget> createState() => _ShimmerWidgetState();
}

class _ShimmerWidgetState extends State<_ShimmerWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _animation = Tween<double>(begin: -1.0, end: 2.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              stops: [
                (_animation.value - 1).clamp(0.0, 1.0),
                _animation.value.clamp(0.0, 1.0),
                (_animation.value + 1).clamp(0.0, 1.0),
              ],
              colors: const [
                Color(0xFFEEEEEE),
                Color(0xFFDDDDDD),
                Color(0xFFEEEEEE),
              ],
            ),
          ),
        );
      },
    );
  }
}

class LocalImage extends StatelessWidget {
  final String assetPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  const LocalImage({
    super.key,
    required this.assetPath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.zero,
      child: Image.asset(
        assetPath,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) {
          return Container(
            width: width,
            height: height,
            color: Colors.grey.shade200,
            child: const Center(
              child: Icon(Icons.image_not_supported),
            ),
          );
        },
      ),
    );
  }
}