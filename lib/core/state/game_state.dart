import 'package:flutter/material.dart';
import '../logging/app_logger.dart';

class GameState extends ChangeNotifier {
  int _fundsMillions;
  int _energyPct;
  int _approvalPct;

  GameState({int fundsMillions = 618, int energyPct = 92, int approvalPct = 88})
    : _fundsMillions = fundsMillions,
      _energyPct = energyPct,
      _approvalPct = approvalPct {
    AppLogger.logInitialization('GameState');
  }

  int get fundsMillions => _fundsMillions;
  int get energyPct => _energyPct;
  int get approvalPct => _approvalPct;

  String get fundsLabel => '${_fundsMillions}M';
  String get fundsCurrencyLabel => '€${_fundsMillions}M';
  String get energyLabel => '$_energyPct%';
  String get approvalLabel => '$_approvalPct%';

  void setFundsMillions(int value) {
    final oldValue = _fundsMillions;
    final clamped = value < 0 ? 0 : value;

    // 🔍 VALIDACIÓN: Dinero negativo
    AppLogger.validateFundsChange(oldValue, clamped);

    if (clamped == _fundsMillions) return;

    _fundsMillions = clamped;
    AppLogger.gameStateChange(
      field: 'fundsMillions',
      oldValue: oldValue,
      newValue: clamped,
    );
    notifyListeners();
  }

  void addFundsMillions(int delta) {
    final oldValue = _fundsMillions;
    final newValue = _fundsMillions + delta;

    // 🔍 VALIDACIÓN antes de aplicar
    AppLogger.validateFundsChange(oldValue, newValue);
    setFundsMillions(newValue);
  }

  void setEnergyPct(int value) {
    final oldValue = _energyPct;
    final clamped = value.clamp(0, 100);

    // 🔍 VALIDACIÓN
    AppLogger.validatePercentage('Energy', oldValue, clamped);

    if (clamped == _energyPct) return;
    _energyPct = clamped;
    AppLogger.gameStateChange(
      field: 'energyPct',
      oldValue: oldValue,
      newValue: clamped,
    );
    notifyListeners();
  }

  void setApprovalPct(int value) {
    final oldValue = _approvalPct;
    final clamped = value.clamp(0, 100);

    // 🔍 VALIDACIÓN
    AppLogger.validatePercentage('Approval', oldValue, clamped);

    if (clamped == _approvalPct) return;
    _approvalPct = clamped;
    AppLogger.gameStateChange(
      field: 'approvalPct',
      oldValue: oldValue,
      newValue: clamped,
    );
    notifyListeners();
  }
}

class GameStateScope extends InheritedNotifier<GameState> {
  const GameStateScope({
    super.key,
    required GameState state,
    required super.child,
  }) : super(notifier: state);

  static GameState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<GameStateScope>();
    assert(scope != null, 'GameStateScope not found in widget tree');
    return scope!.notifier!;
  }
}
