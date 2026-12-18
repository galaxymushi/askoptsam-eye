import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Primary directional movement of the camera.
enum CameraMoveDirection { none, left, right, upward, downward }

/// Disambiguation between camera movement (device rotation/translation)
/// and movement occurring within the scene's field of view.
enum MotionSource { stationary, cameraMovement, sceneMovement, both }

/// Snapshot of the camera motion state at a specific point in time.
class CameraMotionState {
  const CameraMotionState({
    required this.direction,
    required this.source,
    required this.hasSceneMotion,
    required this.angularVelocity,
    required this.linearAcceleration,
    required this.timestamp,
    this.patternDescription,
  });

  final CameraMoveDirection direction;
  final MotionSource source;
  final bool hasSceneMotion;
  final double angularVelocity;
  final double linearAcceleration;
  final DateTime timestamp;
  final String? patternDescription;

  bool get isMoving => direction != CameraMoveDirection.none || hasSceneMotion;

  /// Returns clear, natural language human descriptions matching the exact
  /// requirement specifications in English and Swahili.
  String describe({String lang = 'sw'}) {
    final isEn = lang.toLowerCase().startsWith('en');

    if (direction == CameraMoveDirection.none && !hasSceneMotion) {
      return isEn
          ? 'The camera is steady and the scene is quiet.'
          : 'Kamera imetulia na hakuna mwendo kwenye mazingira.';
    }

    if (direction == CameraMoveDirection.none && hasSceneMotion) {
      return isEn
          ? 'The camera is steady, but I detect movement within the field of view.'
          : 'Kamera imetulia, lakini ninatambua mwendo ndani ya uwanja wa maono.';
    }

    final String dirStrEn;
    final String dirStrSw;
    switch (direction) {
      case CameraMoveDirection.left:
        dirStrEn = 'The camera has moved towards the left';
        dirStrSw = 'Kamera imegeukia upande wa kushoto';
        break;
      case CameraMoveDirection.right:
        dirStrEn = 'The camera has moved towards the right';
        dirStrSw = 'Kamera imegeukia upande wa kulia';
        break;
      case CameraMoveDirection.upward:
        dirStrEn = 'The camera has tilted upward';
        dirStrSw = 'Kamera imeinuliwa juu';
        break;
      case CameraMoveDirection.downward:
        dirStrEn = 'The camera has tilted downward';
        dirStrSw = 'Kamera imeelekezwa chini';
        break;
      case CameraMoveDirection.none:
        dirStrEn = 'The camera is steady';
        dirStrSw = 'Kamera imetulia';
        break;
    }

    if (hasSceneMotion) {
      return isEn
          ? '$dirStrEn. I can also detect movement within the current field of view.'
          : '$dirStrSw. Pia ninatambua mwendo ndani ya uwanja wa sasa wa maono.';
    }

    return isEn ? '$dirStrEn.' : '$dirStrSw.';
  }
}

/// Advanced real-time motion and visual tracking service for AskOptSam.
/// Combines hardware IMU (Gyroscope & Accelerometer) sensor fusion with
/// camera optical frame activity to identify directional movement and
/// distinguish physical phone movement from in-scene movement.
class CameraMotionTracker extends ChangeNotifier {
  CameraMotionTracker._();

  static final CameraMotionTracker instance = CameraMotionTracker._();

  // Angular velocity thresholds (radians/second)
  // Rejects natural hand micro-tremors (<0.32 rad/s) while immediately
  // catching intentional camera reorientation.
  static const double _gyroThreshold = 0.38;
  static const double _accelThreshold = 1.6; // m/s^2 above gravity

  StreamSubscription<GyroscopeEvent>? _gyroSub;
  StreamSubscription<UserAccelerometerEvent>? _accelSub;

  CameraMotionState _currentState = CameraMotionState(
    direction: CameraMoveDirection.none,
    source: MotionSource.stationary,
    hasSceneMotion: false,
    angularVelocity: 0.0,
    linearAcceleration: 0.0,
    timestamp: DateTime.now(),
  );

  final List<CameraMotionState> _history = [];
  Timer? _decayTimer;
  Timer? _sceneMotionDecayTimer;
  bool _sceneMotionActive = false;
  bool _isTracking = false;

  CameraMotionState get currentState => _currentState;
  bool get isTracking => _isTracking;
  List<CameraMotionState> get history => List.unmodifiable(_history);

  /// Starts listening to device motion sensors.
  void startTracking() {
    if (_isTracking) return;
    _isTracking = true;

    try {
      _gyroSub = gyroscopeEventStream(samplingPeriod: SensorInterval.uiInterval)
          .listen(
            _onGyroscopeEvent,
            onError: (e) {
              debugPrint('CameraMotionTracker gyro error: $e');
            },
          );
    } catch (e) {
      debugPrint('CameraMotionTracker gyro init failed: $e');
    }

    try {
      _accelSub =
          userAccelerometerEventStream(
            samplingPeriod: SensorInterval.uiInterval,
          ).listen(
            _onAccelerometerEvent,
            onError: (e) {
              debugPrint('CameraMotionTracker accel error: $e');
            },
          );
    } catch (e) {
      debugPrint('CameraMotionTracker accel init failed: $e');
    }
  }

  /// Pauses sensor tracking to preserve battery when camera is closed.
  void stopTracking() {
    _isTracking = false;
    _gyroSub?.cancel();
    _gyroSub = null;
    _accelSub?.cancel();
    _accelSub = null;
    _decayTimer?.cancel();
    _sceneMotionDecayTimer?.cancel();
  }

  void _onGyroscopeEvent(GyroscopeEvent event) {
    // In Android portrait orientation:
    // event.y > 0: rotation towards the left (panning left)
    // event.y < 0: rotation towards the right (panning right)
    // event.x > 0: tilting downwards (screen faces down)
    // event.x < 0: tilting upwards (screen faces up)
    final double y = event.y;
    final double x = event.x;
    final double z = event.z;
    final double totalAngularSpeed = math.sqrt(x * x + y * y + z * z);

    CameraMoveDirection dir = CameraMoveDirection.none;

    if (totalAngularSpeed >= _gyroThreshold) {
      if (y.abs() > x.abs()) {
        // Horizontal pan is dominant
        dir = y > 0 ? CameraMoveDirection.left : CameraMoveDirection.right;
      } else {
        // Vertical tilt is dominant
        dir = x < 0 ? CameraMoveDirection.upward : CameraMoveDirection.downward;
      }
    }

    _updateMotionState(direction: dir, angularVelocity: totalAngularSpeed);
  }

  void _onAccelerometerEvent(UserAccelerometerEvent event) {
    final double linearSpeed = math.sqrt(
      event.x * event.x + event.y * event.y + event.z * event.z,
    );
    if (linearSpeed > _accelThreshold) {
      _currentState = CameraMotionState(
        direction: _currentState.direction,
        source: _currentState.source,
        hasSceneMotion: _currentState.hasSceneMotion,
        angularVelocity: _currentState.angularVelocity,
        linearAcceleration: linearSpeed,
        timestamp: DateTime.now(),
        patternDescription: _currentState.patternDescription,
      );
    }
  }

  /// Ingests scene frame difference from camera frame analyzer.
  /// [changeRatio] indicates pixel luminance shift between consecutive frames.
  void notifySceneFrameActivity(double changeRatio) {
    if (changeRatio > 0.08) {
      _sceneMotionActive = true;
      _sceneMotionDecayTimer?.cancel();
      _sceneMotionDecayTimer = Timer(const Duration(milliseconds: 1600), () {
        _sceneMotionActive = false;
        _recalculateState();
      });
      _recalculateState();
    }
  }

  void _updateMotionState({
    required CameraMoveDirection direction,
    required double angularVelocity,
  }) {
    if (direction != CameraMoveDirection.none) {
      _decayTimer?.cancel();
      _decayTimer = Timer(const Duration(milliseconds: 900), () {
        _updateMotionState(
          direction: CameraMoveDirection.none,
          angularVelocity: 0.0,
        );
      });
    }

    MotionSource source;
    final bool hasCameraMotion = direction != CameraMoveDirection.none;
    if (hasCameraMotion && _sceneMotionActive) {
      source = MotionSource.both;
    } else if (hasCameraMotion) {
      source = MotionSource.cameraMovement;
    } else if (_sceneMotionActive) {
      source = MotionSource.sceneMovement;
    } else {
      source = MotionSource.stationary;
    }

    final newState = CameraMotionState(
      direction: direction,
      source: source,
      hasSceneMotion: _sceneMotionActive,
      angularVelocity: angularVelocity,
      linearAcceleration: _currentState.linearAcceleration,
      timestamp: DateTime.now(),
      patternDescription: _analyzeRecurringPatterns(),
    );

    if (_currentState.direction != newState.direction ||
        _currentState.source != newState.source ||
        _currentState.hasSceneMotion != newState.hasSceneMotion) {
      _currentState = newState;
      _recordHistory(newState);
      notifyListeners();
    }
  }

  void _recalculateState() {
    _updateMotionState(
      direction: _currentState.direction,
      angularVelocity: _currentState.angularVelocity,
    );
  }

  void _recordHistory(CameraMotionState state) {
    if (state.direction == CameraMoveDirection.none && !state.hasSceneMotion) {
      return;
    }
    _history.add(state);
    if (_history.length > 25) {
      _history.removeAt(0);
    }
  }

  /// Analyzes recent movement records to identify recurring movement patterns.
  String? _analyzeRecurringPatterns() {
    if (_history.length < 4) return null;
    final recent = _history.sublist(_history.length - 4);
    final directions = recent.map((s) => s.direction).toList();

    // Check for continuous panning back and forth
    if (directions.contains(CameraMoveDirection.left) &&
        directions.contains(CameraMoveDirection.right)) {
      return 'panning_back_and_forth';
    }

    // Check for repetitive tilting
    if (directions.contains(CameraMoveDirection.upward) &&
        directions.contains(CameraMoveDirection.downward)) {
      return 'tilting_up_down';
    }

    return null;
  }

  /// Simulates a directional event for testing or unit verification.
  @visibleForTesting
  void simulateMovementForTesting({
    required CameraMoveDirection direction,
    required bool hasSceneMotion,
    double angularVelocity = 1.2,
  }) {
    _sceneMotionActive = hasSceneMotion;
    _updateMotionState(direction: direction, angularVelocity: angularVelocity);
  }

  /// Returns the current human-readable movement report for the assistant.
  String getCurrentReport({String lang = 'sw'}) {
    return _currentState.describe(lang: lang);
  }
}
