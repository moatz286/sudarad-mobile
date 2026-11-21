import 'package:dio/dio.dart';
import 'dio_client.dart';
import 'radiologist_api.dart';

/// A medical/imaging center account.
class MedicalCenter {
  final String id;
  final String name;
  final String? address;
  final String? phone;
  final bool isVerified;
  final String? city;
  final double? latitude;
  final double? longitude;
  final String? website;
  final String? accountNumber;
  final String? walletAccountId;
  final bool walletVerified;
  final List<String> availableScans;

  MedicalCenter({
    required this.id,
    required this.name,
    this.address,
    this.phone,
    required this.isVerified,
    this.city,
    this.latitude,
    this.longitude,
    this.website,
    this.accountNumber,
    this.walletAccountId,
    this.walletVerified = false,
    this.availableScans = const [],
  });

  factory MedicalCenter.fromJson(Map<String, dynamic> json) => MedicalCenter(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        address: json['address'] as String?,
        phone: json['phone'] as String?,
        isVerified: json['isVerified'] as bool? ?? false,
        city: json['city'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        website: json['website'] as String?,
        accountNumber: json['accountNumber'] as String?,
        walletAccountId: json['walletAccountId'] as String?,
        walletVerified: json['walletVerifiedAt'] != null,
        availableScans: (json['availableScans'] as List?)?.cast<String>() ?? const [],
      );
}

/// The price a center charges for one modality/subtype combination, and
/// whether it's been approved by the platform.
class CenterPricingItem {
  final String id;
  final String modality;
  final String modalitySubtype;
  final double price;
  final bool isApproved;
  final DateTime? approvedAt;

  CenterPricingItem({
    required this.id,
    required this.modality,
    required this.modalitySubtype,
    required this.price,
    required this.isApproved,
    this.approvedAt,
  });

  factory CenterPricingItem.fromJson(Map<String, dynamic> json) => CenterPricingItem(
        id: json['id'] as String,
        modality: json['modality'] as String? ?? '',
        modalitySubtype: json['modalitySubtype'] as String? ?? '',
        price: (json['price'] as num?)?.toDouble() ?? 0,
        isApproved: json['isApproved'] as bool? ?? false,
        approvedAt: json['approvedAt'] != null ? DateTime.tryParse(json['approvedAt'] as String) : null,
      );
}

/// The center's uploaded report template / letterhead (see
/// [CentersApi.myReportTemplate]).
class CenterReportTemplate {
  final bool hasTemplate;
  final String? fileName;

  /// Text extracted from a PDF/DOCX template (null for image templates).
  final String? text;

  CenterReportTemplate({required this.hasTemplate, this.fileName, this.text});

  factory CenterReportTemplate.fromJson(Map<String, dynamic> json) =>
      CenterReportTemplate(
        hasTemplate: json['hasTemplate'] as bool? ?? false,
        fileName: json['fileName'] as String?,
        text: json['text'] as String?,
      );
}

/// Client for the `/centers/*` endpoints — center profile, pricing, and
/// radiologist contracts.
class CentersApi {
  final Dio _dio = DioClient.instance.dio;

  /// The current center-admin's own center.
  Future<MedicalCenter> myCenter() async {
    final response = await _dio.get('/centers/my-center');
    return MedicalCenter.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Updates a center's general profile fields.
  Future<MedicalCenter> updateGeneral(
    String id, {
    required String name,
    required String address,
    required String phone,
    String? city,
    double? latitude,
    double? longitude,
    String? website,
    String? accountNumber,
    String? walletAccountId,
  }) async {
    final response = await _dio.patch('/centers/$id', data: {
      'name': name,
      'address': address,
      'phone': phone,
      'city': ?city,
      'latitude': ?latitude,
      'longitude': ?longitude,
      'website': ?website,
      'accountNumber': ?accountNumber,
      'walletAccountId': ?walletAccountId,
    });
    return MedicalCenter.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Updates the current center's list of available scan/modality types.
  Future<MedicalCenter> updateScans(List<String> availableScans) async {
    final response = await _dio.patch('/centers/my', data: {
      'availableScans': availableScans,
    });
    return MedicalCenter.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// All pricing entries for a center.
  Future<List<CenterPricingItem>> getPricing(String centerId) async {
    final response = await _dio.get('/centers/$centerId/pricing');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => CenterPricingItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Adds a price for a modality/subtype the center doesn't yet have
  /// pricing for; the new entry starts unapproved until the platform
  /// reviews it.
  Future<CenterPricingItem> addPricing(
    String centerId, {
    required String modality,
    required String modalitySubtype,
    required double price,
  }) async {
    final response = await _dio.post('/centers/$centerId/pricing', data: {
      'modality': modality,
      'modalitySubtype': modalitySubtype,
      'price': price,
    });
    return CenterPricingItem.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Updates an existing pricing entry's price/modality fields.
  Future<CenterPricingItem> updatePricing(
    String pricingId, {
    required String modality,
    required String modalitySubtype,
    required double price,
  }) async {
    final response = await _dio.patch('/centers/pricing/$pricingId', data: {
      'modality': modality,
      'modalitySubtype': modalitySubtype,
      'price': price,
    });
    return CenterPricingItem.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Radiologists currently (or previously) contracted with a center.
  Future<List<ContractedRadiologist>> getContracts(String centerId) async {
    final response = await _dio.get('/centers/$centerId/contracts');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => ContractedRadiologist.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// The backend's createContract endpoint has no request body — any
  /// contract-terms fields are discarded server-side, so none are sent here.
  Future<void> createContract(String centerId, String radiologistId) async {
    await _dio.post('/centers/$centerId/contracts/$radiologistId');
  }

  /// Ends an active contract between a center and a radiologist.
  Future<void> terminateContract(String contractId) async {
    await _dio.patch('/centers/contracts/$contractId/terminate');
  }

  /// Info about the center's uploaded report template / letterhead.
  Future<CenterReportTemplate> myReportTemplate() async {
    final response = await _dio.get('/centers/my/report-template');
    return CenterReportTemplate.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  /// Uploads the report template (PNG/JPG letterhead image, PDF or DOCX),
  /// replacing any existing one.
  Future<CenterReportTemplate> uploadReportTemplate(String filePath) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
    });
    final response =
        await _dio.post('/centers/my/report-template', data: formData);
    return CenterReportTemplate.fromJson(
        (response.data['data'] ?? response.data) as Map<String, dynamic>);
  }

  Future<void> deleteReportTemplate() async {
    await _dio.delete('/centers/my/report-template');
  }
}
