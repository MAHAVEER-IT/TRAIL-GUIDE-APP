import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:sensors_plus/sensors_plus.dart';

enum TrackingState {
  gpsActive,
  deadReckoning,
}

class PdrSensorFusionService extends ChangeNotifier {
  // Config parameters
  double _userHeight = 1.75; // Default height in meters
  double get userHeight => _userHeight;
  set userHeight(double value) {
    _userHeight = value;
    _strideLength = 0.4 * value;
    notifyListeners();
  }

  late double _strideLength = 0.4 * _userHeight;
  double get strideLength => _strideLength;

  // Real-time states
  TrackingState _currentState = TrackingState.deadReckoning;
  TrackingState get currentState => _currentState;

  double _currentLat = 10.82804; // Defaults to Sri Eshwar Campus center
  double get currentLat => _currentLat;

  double _currentLng = 77.06054;
  double get currentLng => _currentLng;

  double _currentAlt = 250.0;
  double get currentAlt => _currentAlt;

  double _heading = 0.0; // In degrees (0-360)
  double get heading => _heading;

  int _stepsCount = 0;
  int get stepsCount => _stepsCount;

  double _latestGpsAccuracy = 100.0;
  double get latestGpsAccuracy => _latestGpsAccuracy;

  // Stream Subscriptions
  StreamSubscription<Position>? _gpsSubscription;
  StreamSubscription<UserAccelerometerEvent>? _userAccelSubscription;
  StreamSubscription<AccelerometerEvent>? _accelSubscription;
  StreamSubscription<MagnetometerEvent>? _magnetometerSubscription;
  Timer? _gpsWatchdogTimer;

  // Sensor variables for tilt-compensation heading
  double _accelX = 0.0, _accelY = 0.0, _accelZ = 9.8;
  double _magX = 0.0, _magY = 0.0, _magZ = 0.0;
  
  // Peak detection variables for step counting
  DateTime _lastStepTime = DateTime.now();
  double _accelFilterVal = 0.0;
  final double _filterAlpha = 0.3; // Low pass filter alpha
  final double _stepThreshold = 1.8; // User acceleration magnitude threshold (m/s^2)
  final int _stepDebounceMs = 350; // Minimum time between steps

  // Liveness trackers
  DateTime _lastGpsTime = DateTime.now();
  bool _isTracking = false;
  bool get isTracking => _isTracking;

  /// Start monitoring sensor fusion & GPS updates
  void startTracking() {
    if (_isTracking) return;
    _isTracking = true;
    _currentState = TrackingState.deadReckoning;

    // 1. Initialize GPS position listener
    _gpsSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
      ),
    ).listen(
      _onGpsUpdate,
      onError: (e) {
        _switchToDeadReckoning();
      },
    );

    // 2. Accelerometer listener (with gravity) for tilt angles
    _accelSubscription = accelerometerEventStream().listen(
      (AccelerometerEvent event) {
        _accelX = event.x;
        _accelY = event.y;
        _accelZ = event.z;
        _updateHeading();
      },
      onError: (e) => debugPrint('Accelerometer missing or failed: $e'),
    );

    // 3. Magnetometer listener for compass direction
    _magnetometerSubscription = magnetometerEventStream().listen(
      (MagnetometerEvent event) {
        _magX = event.x;
        _magY = event.y;
        _magZ = event.z;
        _updateHeading();
      },
      onError: (e) => debugPrint('Magnetometer missing or failed: $e'),
    );

    // 4. User Accelerometer listener (gravity removed) for step detection
    _userAccelSubscription = userAccelerometerEventStream().listen(
      _onUserAccelerometerUpdate,
      onError: (e) => debugPrint('User Accelerometer missing or failed: $e'),
    );

    // 5. Watchdog Timer to swap to PDR mode if GPS halts
    _gpsWatchdogTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_currentState == TrackingState.gpsActive) {
        final elapsed = DateTime.now().difference(_lastGpsTime).inSeconds;
        if (elapsed > 8) {
          _switchToDeadReckoning();
        }
      }
    });

    notifyListeners();
  }

  /// Pause sensor and GPS listeners to conserve battery
  void stopTracking() {
    _gpsSubscription?.cancel();
    _accelSubscription?.cancel();
    _magnetometerSubscription?.cancel();
    _userAccelSubscription?.cancel();
    _gpsWatchdogTimer?.cancel();
    
    _isTracking = false;
    notifyListeners();
  }

  void _onGpsUpdate(Position position) {
    _lastGpsTime = DateTime.now();
    _latestGpsAccuracy = position.accuracy;

    if (position.accuracy < 30.0) {
      _currentState = TrackingState.gpsActive;
      _currentLat = position.latitude;
      _currentLng = position.longitude;
      _currentAlt = position.altitude;
      notifyListeners();
    }
  }

  void _switchToDeadReckoning() {
    if (_currentState == TrackingState.deadReckoning) return;
    _currentState = TrackingState.deadReckoning;
    notifyListeners();
  }

  void _onUserAccelerometerUpdate(UserAccelerometerEvent event) {
    // 3D Magnitude calculation of user acceleration
    final double mag = sqrt(event.x * event.x + event.y * event.y + event.z * event.z);

    // Smooth accelerometer signal with low pass filter
    _accelFilterVal = _filterAlpha * mag + (1.0 - _filterAlpha) * _accelFilterVal;

    final now = DateTime.now();
    final elapsedMs = now.difference(_lastStepTime).inMilliseconds;

    // Detect steps: acceleration magnitude crosses threshold + debounce window
    if (_accelFilterVal > _stepThreshold && elapsedMs > _stepDebounceMs) {
      _stepsCount++;
      _lastStepTime = now;
      
      // If GPS is Denied/Offline, advance coordinates relative to previous state
      if (_currentState == TrackingState.deadReckoning) {
        _advanceDeadReckoningCoordinates();
      } else {
        notifyListeners();
      }
    }
  }

  void _updateHeading() {
    try {
      // Normalize accelerometer inputs
      double ax = _accelX;
      double ay = _accelY;
      double az = _accelZ;
      final normA = sqrt(ax * ax + ay * ay + az * az);
      if (normA > 0) {
        ax /= normA;
        ay /= normA;
        az /= normA;
      }

      // Roll & Pitch tilt angles
      final roll = atan2(ay, az);
      final pitch = atan2(-ax, ay * sin(roll) + az * cos(roll));

      // Project magnetic field vectors onto the horizontal plane
      final xh = _magX * cos(pitch) + _magY * sin(pitch) * sin(roll) + _magZ * sin(pitch) * cos(roll);
      final yh = _magY * cos(roll) - _magZ * sin(roll);

      // Calculate tilt-compensated heading (radians)
      final headingRad = atan2(-yh, xh);
      double headingDeg = headingRad * 180.0 / pi;

      // Wrap heading between 0 and 360 degrees
      if (headingDeg < 0) {
        headingDeg += 360.0;
      }

      _heading = headingDeg;
      notifyListeners();
    } catch (e) {
      // Fallback directly to simple raw orientation on math failure
      double headingDeg = atan2(_magY, _magX) * 180.0 / pi;
      if (headingDeg < 0) headingDeg += 360.0;
      _heading = headingDeg;
      notifyListeners();
    }
  }

  void _advanceDeadReckoningCoordinates() {
    // Heading in radians (clockwise from North, 0 deg = North)
    final headingRad = _heading * pi / 180.0;

    // Stride displacement vectors (Displacement North & East in meters)
    final deltaNorth = _strideLength * cos(headingRad);
    final deltaEast = _strideLength * sin(headingRad);

    // Approximate conversions to LatLng degrees
    // Latitude offset: 111,111 meters = 1 degree Latitude
    final double deltaLat = deltaNorth / 111111.0;

    // Longitude offset: 111,111 * cos(latitude) meters = 1 degree Longitude
    final double latRad = _currentLat * pi / 180.0;
    final double deltaLng = deltaEast / (111111.0 * cos(latRad));

    _currentLat += deltaLat;
    _currentLng += deltaLng;

    notifyListeners();
  }

  /// Allow manually overriding current position coordinates (calibration tool)
  void calibrateLocation(double lat, double lng, double alt) {
    _currentLat = lat;
    _currentLng = lng;
    _currentAlt = alt;
    notifyListeners();
  }

  @override
  void dispose() {
    stopTracking();
    super.dispose();
  }
}
