import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/services/age_verification_store.dart';

/// In-memory 18+ confirmation — drives locked product UI rebuilds.
final ageVerifiedProvider = StateProvider<bool>((ref) => false);

Future<void> hydrateAgeVerifiedProvider(WidgetRef ref) async {
  final v = await AgeVerificationStore.isVerified();
  ref.read(ageVerifiedProvider.notifier).state = v;
}
