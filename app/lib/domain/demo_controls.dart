/// Optional demonstration capabilities; presentation never imports fake adapters.
const demoPhoneCode = '123456';

abstract interface class DemoPhoneAuth {}

abstract interface class DemoTripControl {
  void debugSimulateStop();
}

abstract interface class DemoWalletControl {
  void debugSetLaunch(bool inLaunch);
}

abstract interface class DemoDriverControl {
  void debugApprove();
  void debugReject();
}

abstract interface class DemoRegistrationControl {
  void debugApprove();
  void debugObserve();
  void debugReject();
}

abstract interface class DemoDriverTripControl {
  String get debugPin;
}
