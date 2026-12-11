import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/application/features/ride/ride_search.dart';
import 'package:motoya/composition/features/ride/offer_service.dart';
import 'package:motoya/domain/features/ride/ride_search_controller.dart';
export 'package:motoya/application/features/ride/ride_search.dart'
    show RideSearchState;

class RideSearchController extends Notifier<RideSearchState> {
  late RideSearchUseCase _useCase;
  @override
  RideSearchState build() {
    _useCase = RideSearchUseCase(
      ref.read(offerServiceProvider),
      onChanged: (next) {
        if (ref.mounted) state = next;
      },
    );
    ref.onDispose(_useCase.dispose);
    return _useCase.state;
  }

  void start(RideDraft draft) => _useCase.start(draft);
  void changeOffer(double delta) => _useCase.changeOffer(delta);
  void setOffer(double value) => _useCase.setOffer(value);
  void resendOffer() => _useCase.resendOffer();
  void reject(String driverId) => _useCase.reject(driverId);
  Future<void> accept(String driverId) => _useCase.accept(driverId);
  void cancel({String? reason}) => _useCase.cancel(reason: reason);
}
