import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Doka 式 scan 返回的最小客户端模型。
///
/// 服务端契约来自对 Doka 1.3.20 的反编译：
/// `POST ai_camera/v2`（multipart）→ `BaseRespEntity<CameraData>`。
/// 客户端只消费真正会用到的字段，其余字段保留在 [raw] 里。
/// 服务端 `AiCameraFilters` 的一张滤镜卡：主推 + 同风格备选。
class ScanFilterOption {
  const ScanFilterOption({
    required this.id,
    required this.name,
    this.reason = '',
  });

  final String id;
  final String name;
  final String reason;
}

class ScanPlan {
  const ScanPlan({
    required this.cropRect,
    required this.reason,
    required this.focalLength,
    required this.bodyRange,
    required this.subAreaSize,
    required this.filterName,
    this.templateUrl,
    this.subjectLabel = '',
    this.subjectKind = '',
    this.visionSource = '',
    this.filterId = 'none',
    this.filterReason = '',
    this.filterCandidates = const <ScanFilterOption>[],
    this.moveDirection = 'hold',
    this.moveSide = 'hold',
    this.moveSteps = 0,
    this.moveMeters = 0,
    this.currentDistanceMeters = 0,
    this.targetDistanceMeters = 0,
    this.distanceLabel = '',
    this.moveHint = '',
    this.recommendedAspect = '',
    this.aspectReason = '',
    this.recommendedLens = 'wide',
    this.lensReason = '',
    this.personaName = '流小萤',
    this.personaLine = '',
    this.targetBox = const [],
    this.targetCenterX = 0.5,
    this.targetCenterY = 0.47,
    this.targetHeight = 0.6,
  });

  /// `SubAreaRectNorm`：X/Y/W/H，相对完整取景画幅归一化。
  final List<double> cropRect;
  final String reason;
  final String focalLength;
  final String bodyRange;
  final String subAreaSize;
  final String filterName;
  final String? templateUrl;
  final String subjectLabel;
  final String subjectKind;
  final String visionSource;
  final String filterId;
  final String filterReason;
  final List<ScanFilterOption> filterCandidates;
  final String moveDirection;
  final String moveSide;
  final int moveSteps;
  final double moveMeters;
  final double currentDistanceMeters;
  final double targetDistanceMeters;
  final String distanceLabel;
  final String moveHint;
  final String recommendedAspect;
  final String aspectReason;
  final String recommendedLens;
  final String lensReason;
  final String personaName;
  final String personaLine;

  /// 主体应该落位的目标框（完整取景画幅归一化）。
  /// 客户端的目标环和左右/前后偏差都基于它，保证与后端同源。
  final List<double> targetBox;
  final double targetCenterX;
  final double targetCenterY;
  final double targetHeight;

  /// Doka 的 `ExifFocalLength` 实际被客户端当成变焦倍率使用（1.0/2.0/3.0…）。
  /// 我们后端历史上也发过 26/52 这类毫米值，这里把两种约定都归一化。
  double? get targetZoom {
    final value = double.tryParse(focalLength.trim());
    if (value == null || value <= 0) return null;
    if (value <= 10.5) return value;
    if (value <= 260) return value / 26.0;
    return null;
  }

  /// 服务端优先回 FilterId；旧服务端只回滤镜名时再映射到本地胶片 id。
  String get effectiveFilterId => filterId != 'none'
      ? filterId
      : switch (filterName) {
          'Doka S50' || 'S50' => 'doka_s50',
          'Doka S100' || 'S100' => 'doka_s100',
          'Doka S160' || 'S160' => 'doka_s160',
          'Doka S200' || 'S200' => 'doka_s200',
          'Doka S400' || 'S400' => 'doka_s400',
          'Doka X100' || 'X100' => 'doka_x100',
          'Doka X400' || 'X400' => 'doka_x400',
          'Classic Chrome' => 'f_classic_chrome',
          'PROVIA' || 'Provia' => 'f_provia',
          'Velvia' => 'f_velvia',
          'CC' => 'f_cc',
          'Classic Neg' => 'f_classic_neg',
          'CN' => 'f_cn',
          'C200' => 'f_c200',
          '160C' => 'f_160c',
          'Pro Neg' => 'f_pro_neg',
          '400H' => 'f_400h',
          'F S100' => 'f_s100',
          'F S400' => 'f_s400',
          'Portra 160' => 'k_portra160',
          'Gold 200' => 'k_gold200',
          'Portra 400' => 'k_portra400',
          'Vista 800' => 'agfa_vista800',
          'AP 100' || 'APX 100' => 'agfa_ap100',
          '清透' || 'Clear' => 'doka_s100',
          '暖调' || 'Warm' => 'f_cn',
          '柔和' || 'Soft' => 'f_pro_neg',
          _ => 'none',
        };

  factory ScanPlan.fromData(Map<String, dynamic> data) {
    Map<String, dynamic> map(dynamic value) =>
        value is Map ? Map<String, dynamic>.from(value) : const {};
    final rect = map(data['SubAreaRectNorm']);
    double n(String key, String lower) {
      final value = (rect[key] as num?) ?? (rect[lower] as num?) ?? 0;
      return value.toDouble();
    }

    final filter = map(data['AiCameraFilter']);
    final target = () {
      final value = data['TargetBox'];
      if (value is List && value.length == 4) {
        return value.map((e) => (e as num).toDouble()).toList();
      }
      return <double>[];
    }();
    return ScanPlan(
      cropRect: [n('X', 'x'), n('Y', 'y'), n('W', 'w'), n('H', 'h')],
      reason: data['ComposeReason']?.toString() ?? '',
      focalLength: data['ExifFocalLength']?.toString() ?? '',
      bodyRange: data['BodyRange']?.toString() ?? '',
      subAreaSize: data['SubAreaSize']?.toString() ?? '',
      filterName: filter['FilterName']?.toString() ?? '',
      templateUrl: data['PredictSubAreaPicURL']?.toString(),
      subjectLabel: data['SubjectLabel']?.toString() ?? '',
      subjectKind: data['SubjectKind']?.toString() ?? '',
      visionSource: data['VisionSource']?.toString() ?? '',
      filterId: (data['FilterId'] ?? filter['FilterId'])?.toString() ?? 'none',
      filterReason:
          (data['FilterReason'] ?? filter['Reason'])?.toString() ?? '',
      filterCandidates: () {
        final raw = data['AiCameraFilters'];
        if (raw is! List) return const <ScanFilterOption>[];
        return raw
            .whereType<Map>()
            .map(
              (item) => ScanFilterOption(
                id: item['FilterId']?.toString() ?? '',
                name: item['FilterName']?.toString() ?? '',
                reason: item['Reason']?.toString() ?? '',
              ),
            )
            .where((item) => item.id.isNotEmpty)
            .toList();
      }(),
      moveDirection: data['MoveDirection']?.toString() ?? 'hold',
      moveSide: data['MoveSide']?.toString() ?? 'hold',
      moveSteps: (data['MoveSteps'] as num?)?.toInt() ?? 0,
      moveMeters: (data['MoveMeters'] as num?)?.toDouble() ?? 0,
      currentDistanceMeters:
          (data['CurrentDistanceMeters'] as num?)?.toDouble() ?? 0,
      targetDistanceMeters:
          (data['TargetDistanceMeters'] as num?)?.toDouble() ?? 0,
      distanceLabel: data['DistanceLabel']?.toString() ?? '',
      moveHint: data['MoveHint']?.toString() ?? '',
      recommendedAspect: data['RecommendedAspect']?.toString() ?? '',
      aspectReason: data['AspectReason']?.toString() ?? '',
      recommendedLens: data['RecommendedLens']?.toString() ?? 'wide',
      lensReason: data['LensReason']?.toString() ?? '',
      personaName: data['PersonaName']?.toString() ?? '流小萤',
      personaLine: data['PersonaLine']?.toString() ?? '',
      targetBox: target,
      targetCenterX:
          (data['TargetCenterX'] as num?)?.toDouble() ??
          (target.length == 4 ? target[0] + target[2] / 2 : 0.5),
      targetCenterY:
          (data['TargetCenterY'] as num?)?.toDouble() ??
          (target.length == 4 ? target[1] + target[3] / 2 : 0.47),
      targetHeight:
          (data['TargetHeight'] as num?)?.toDouble() ??
          (target.length == 4 ? target[3] : 0.6),
    );
  }
}

/// 仅在编译时传入 `--dart-define=PRIME_API_BASE=https://...` 时启用。
/// 未配置时保持纯端侧模式，IPA 不依赖任何外部服务。
class ScanApi {
  ScanApi({String? baseUrl})
    : baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'PRIME_API_BASE',
            defaultValue: 'https://uosar.yosar.cloud',
          );

  final String baseUrl;

  bool get enabled => baseUrl.trim().isNotEmpty;

  Future<ScanPlan?> scan({
    required Uint8List jpeg,
    required String scene,
    required double zoom,
    required double tilt,
    required double roll,
    List<double>? subjectBox,
    String subjectKind = 'person',
    String aiFilterPreferences = '',
    String aspect = '3:4',
    bool useVision = false,
  }) async {
    if (!enabled) return null;
    final uri = Uri.parse(
      '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/ai_camera/v2',
    );
    final request = http.MultipartRequest('POST', uri)
      ..fields['shoot_type'] = 'preview'
      ..fields['direction'] = scene
      ..fields['compose_times'] = '0'
      ..fields['scan_focal_length'] = zoom.toStringAsFixed(2)
      ..fields['ai_filter'] = ''
      ..fields['timestamp'] = DateTime.now().millisecondsSinceEpoch.toString()
      ..fields['comp_scene'] = scene
      ..fields['recommend_mode'] = 'auto'
      ..fields['ai_filter_preferences'] = aiFilterPreferences
      ..fields['language'] = 'zh'
      ..fields['region'] = 'CN'
      ..fields['distribution'] = 'store'
      ..fields['subject_kind'] = subjectKind
      ..fields['aspect'] = aspect
      ..fields['zoom'] = zoom.toStringAsFixed(2)
      ..fields['use_vision'] = useVision ? '1' : '0'
      ..fields['tilt'] = tilt.toStringAsFixed(2)
      ..fields['roll'] = roll.toStringAsFixed(2);
    if (subjectBox != null && subjectBox.length == 4) {
      request.fields['subject_box'] = jsonEncode(subjectBox);
    }
    request.files.add(
      http.MultipartFile.fromBytes('file', jpeg, filename: 'frame.jpg'),
    );
    try {
      // DeepSeek Flash 识图比几何 scan 慢，首次深扫单独放宽超时；
      // 后续实时帧仍走 4 秒，不拖住取景。
      final timeout = useVision
          ? const Duration(seconds: 15)
          : const Duration(seconds: 4);
      final streamed = await request.send().timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = body['data'];
      if (body['code'] != 0 || data is! Map) return null;
      return ScanPlan.fromData(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }

  /// 让 DeepSeek 文本模型把结构化走位改写成流小萤的口令。
  /// 这个请求不阻塞取景，前端先显示本地口令，晚到再替换。
  Future<String?> personaLine({
    required ScanPlan plan,
    required String scene,
    required String subjectKind,
    required String subjectLabel,
  }) async {
    if (!enabled) return null;
    final uri = Uri.parse(
      '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/v1/persona/line',
    );
    try {
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'scene': scene,
              'mode': scene,
              'subject_kind': subjectKind,
              'subject_label': subjectLabel,
              'subject_height': plan.cropRect.length == 4
                  ? plan.cropRect[3]
                  : 0.6,
              'target_height': 0.64,
              'distance': plan.targetDistanceMeters,
              'move_hint': plan.moveHint,
              'move_direction': plan.moveDirection,
              'move_steps': plan.moveSteps,
              'move_meters': plan.moveMeters,
              'current_distance_meters': plan.currentDistanceMeters,
              'target_distance_meters': plan.targetDistanceMeters,
              'filter_name': plan.filterName,
              'filter_reason': plan.filterReason,
              'recommended_aspect': plan.recommendedAspect,
              'recommended_lens': plan.recommendedLens,
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      if (body is! Map || body['code'] != 0) return null;
      final line = (body['data'] as Map?)?['line']?.toString() ?? '';
      return line.trim().isEmpty ? null : line.trim();
    } catch (_) {
      return null;
    }
  }
}
