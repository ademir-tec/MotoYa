import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/data/core/firebase_setup.dart';
import 'package:motoya/data/features/ride/firebase_offer_service.dart';
import 'package:motoya/data/features/ride/offer_service.dart';
import 'package:motoya/domain/features/ride/offer_service.dart';

final offerServiceProvider = Provider<OfferService>((ref) {
  final service = liveServer ? FirebaseOfferService() : FakeOfferService();
  ref.onDispose(service.cancel);
  return service;
});
