import '../core/catalog.dart';

String? presentValue(dynamic value) {
  if (value == null) return null;
  if (value is Iterable) {
    final parts = value.map(presentValue).whereType<String>().toList();
    return parts.isEmpty ? null : parts.join(' · ');
  }
  if (value is bool) return value ? 'Yes' : 'No';
  if (value is num) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }
  final text = value.toString().trim();
  return {
        '',
        'null',
        'not provided',
        'not available',
        'undefined',
      }.contains(text.toLowerCase())
      ? null
      : text;
}

class DetailData {
  DetailData(this.property);
  final Property property;
  Map<String, dynamic> get amp =>
      property.locked ? const {} : property.ampProperty;
  String? get(String key) => presentValue(amp[key]);
  String? get listingId => get('ListingId');
  String? get city =>
      get('City') ?? presentValue(property.metadata['municipality']);
  String? get community =>
      get('CityRegion') ?? presentValue(property.metadata['community']);
  String? get bedrooms {
    final above = get('BedroomsAboveGrade'), below = get('BedroomsBelowGrade');
    if (above != null && below != null) return '$above+$below';
    // Do not manufacture a zero above/below grade component.
    return above ?? get('BedroomsTotal') ?? knownFact('卧室');
  }

  String? knownFact(String key) {
    final value = presentValue(property.detailFacts[key]);
    return value == '未提供' || value == '—' ? null : value;
  }

  String? money(String key) {
    final value = get(key);
    if (value == null) return null;
    final currency = presentValue(property.metadata['currency']);
    // No guessed currency or monthly period for source amounts.
    return currency == null ? value : displayCurrencyPrice('$currency $value');
  }

  String? get tax {
    final amount = money('TaxAnnualAmount');
    if (amount == null) return null;
    final year = get('TaxYear');
    return year == null ? amount : '$amount/$year';
  }

  String? get parkingSummary {
    final garage = get('GarageParkingSpaces') ?? knownFact('车库');
    final parking = get('ParkingSpaces') ?? knownFact('停车位');
    final total = get('ParkingTotal');
    final parts = [
      if (garage != null) 'Garage $garage',
      if (parking != null) 'Parking $parking',
    ];
    if (parts.isEmpty) return total == null ? null : 'Total $total';
    return '${parts.join(' + ')}${total == null ? '' : ' (Total $total)'}';
  }

  String? get garageCount => get('GarageParkingSpaces') ?? knownFact('车库');
  String? get outsideParkingCount => get('ParkingSpaces') ?? knownFact('停车位');
  String? get totalParking => get('ParkingTotal');
  String? get parkingDetails {
    final parts = [
      if (garageCount != null)
        'Garage $garageCount${get('GarageType') == null ? '' : ' · ${get('GarageType')}'}',
      if (outsideParkingCount != null) 'Parking $outsideParkingCount',
      ...[
        'ParkingType1',
        'ParkingType2',
        'ParkingFeatures',
      ].map(get).whereType<String>(),
      if (totalParking != null) 'Total $totalParking',
    ];
    return parts.isEmpty ? null : parts.toSet().join('\n');
  }

  List<String> get virtualTours => {
    for (final key in [
      'VirtualTourURLUnbranded',
      'VirtualTourURLUnbranded2',
      'VirtualTourURLBranded',
      'VirtualTourURLBranded2',
    ])
      if (get(key) case final String value)
        if (Uri.tryParse(value) case final Uri uri)
          if (['http', 'https'].contains(uri.scheme) && uri.host.isNotEmpty)
            value,
  }.toList();
  String? get parkingMetric {
    final garage = garageCount,
        parking = outsideParkingCount,
        total = totalParking;
    if (garage != null && parking != null) {
      final count = total;
      if (garage == '0' && parking == '0' && (total == null || total == '0')) {
        return '0';
      }
      return count == null ? '$garage + $parking' : '$count ($garage+$parking)';
    }
    return total ?? garage ?? parking;
  }

  bool get closed => property.status == 'Sold';
  String get closedLabel =>
      property.kind == ListingKind.rent ? 'Leased' : 'Sold';
  String? get closePrice => closed ? money('ClosePrice') : null;
  String? get daysOnMarket {
    if (property.status == 'Active') {
      final date = DateTime.tryParse(get('ListingContractDate') ?? '');
      if (date != null) {
        final now = DateTime.now();
        final days = DateTime.utc(
          now.year,
          now.month,
          now.day,
        ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
        return days >= 0 ? '$days' : null;
      }
    }
    return get('DaysOnMarket');
  }

  String? get fullAddress => [
    presentValue(property.address),
    city,
    get('PostalCode'),
  ].whereType<String>().join(', ');

  Map<String, String> fields(List<(String, String)> definitions) => {
    for (final (label, key) in definitions)
      if (get(key) case final String value) label: value,
  };
  Map<String, String> get overview => {
    '房源编号': ?listingId,
    if (presentValue(property.category) != null) '物业类别': property.category,
    '交易方式': property.kind == ListingKind.sale ? '出售' : '出租',
    (property.kind == ListingKind.sale ? '成交价' : '成交租金'): ?closePrice,
    '成交日期': ?(closed ? get('CloseDate') : null),
    ...fields([
      ('房龄', 'ApproximateAge'),
      ('建筑风格', 'ArchitecturalStyle'),
      ('地下室', 'Basement'),
      ('挂牌日期', 'ListingContractDate'),
      ('居住状态', 'OccupantType'),
      ('连接建筑', 'LinkYN'),
      ('房间总数', 'RoomsTotal'),
    ]),
    '入住时间': ?(get('PossessionDate') ?? get('PossessionType')),
    ...fields([('入住说明', 'PossessionDetails')]),
    '在市天数': ?daysOnMarket,
    if (get('LivingAreaRange') != null) '居住面积范围': get('LivingAreaRange')!,
    if (get('KitchensAboveGrade') != null) '厨房': get('KitchensAboveGrade')!,
    '停车位': ?parkingDetails,
    if (money('AssociationFee') != null) '管理费': money('AssociationFee')!,
    ...fields([('公共设施', 'AssociationAmenities')]),
    '年度地税': ?tax,
    ...fields([('经纪公司', 'ListOfficeName')]),
  };

  Map<String, Map<String, String>> get groups => {
    '基本资料': {
      if (presentValue(property.category) != null) '物业类别': property.category,
      if (presentValue(property.type) != null) '房屋类型': property.type,
      '社区': ?community,
      '城市': ?city,
    },
    '物业资料': {
      ...fields([('储物柜', 'Locker')]),
      '停车位': ?parkingDetails,
      if (money('AssociationFee') != null) '管理费': money('AssociationFee')!,
      if (get('LivingAreaRange') != null) '居住面积范围': get('LivingAreaRange')!,
      '年度地税': ?tax,
      '房源编号': ?listingId,
      ...fields([('零售面积', 'RetailArea')]),
    },
    '室内空间': {
      ...fields([
        ('卧室总数', 'BedroomsTotal'),
        ('地上卧室', 'BedroomsAboveGrade'),
        ('地下卧室', 'BedroomsBelowGrade'),
      ]),
      if (get('BathroomsTotalInteger') ?? knownFact('卫生间') case final String v)
        '卫生间': v,
      ...fields([('厨房', 'KitchensAboveGrade')]),
      ...fields([('包含物品', 'Inclusions')]),
    },
    '冷暖设施': fields([
      ('空调', 'Cooling'),
      ('供暖方式', 'HeatTypeMulti'),
      ('供暖能源', 'HeatSourceMulti'),
    ]),
    '建筑资料': fields([
      ('物业管理公司', 'PropertyManagementCompany'),
      ('楼宇名称', 'BuildingName'),
      ('宠物规定', 'PetsAllowed'),
      ('建筑材料', 'ConstructionMaterials'),
      ('地下室', 'Basement'),
      ('安保设施', 'SecurityFeatures'),
      ('物业特色', 'PropertyFeatures'),
      ('外部特色', 'ExteriorFeatures'),
      ('内部特色', 'InteriorFeatures'),
      ('地基', 'FoundationDetails'),
      ('屋顶', 'Roof'),
      ('阳台', 'BalconyType'),
      ('连接建筑', 'LinkYN'),
    ]),
    '土地资料': fields([
      ('土地宽度', 'LotWidth'),
      ('土地进深', 'LotDepth'),
      ('土地单位', 'LotSizeUnits'),
      ('土地形状', 'LotShape'),
      ('土地面积', 'LotSizeArea'),
      ('土地尺寸', 'LotSizeDimensions'),
      ('土地不规则说明', 'LotIrregularities'),
      ('土地面积范围（英亩）', 'LotSizeRangeAcres'),
      ('规划用途', 'Zoning'),
      ('交叉路口', 'CrossStreet'),
    ]),
    '其他资料': fields([
      ('景观', 'View'),
      ('零售面积', 'RetailArea'),
      ('污水系统', 'Sewer'),
      ('岸线', 'Shoreline'),
      ('岸线预留地', 'ShorelineAllowance'),
      ('岸线朝向', 'ShorelineExposureMulti'),
      ('地形', 'Topography'),
      ('临水宽度', 'WaterFrontage'),
      ('滨水特色', 'WaterfrontFeatures'),
      ('水景', 'WaterView'),
    ]),
  }..removeWhere((key, value) => value.isEmpty);

  Map<String, String> get location => {
    '城市': ?city,
    '社区': ?community,
    ...fields([('交叉路口', 'CrossStreet'), ('路线说明', 'Directions')]),
  };
}

// A unit is known only if explicitly supplied, including contract Cm/In fields.
(double, double)? roomSizeMetres(Map<String, dynamic> room) {
  final length = room['RoomLength'], width = room['RoomWidth'];
  final unit = presentValue(room['RoomLengthWidthUnits'])?.toLowerCase();
  final factor = switch (unit) {
    'meters' || 'metres' || 'meter' || 'metre' || 'm' => 1.0,
    'feet' || 'foot' || 'ft' => .3048,
    'centimeters' || 'centimetres' || 'cm' => .01,
    'inches' || 'in' => .0254,
    _ => null,
  };
  if (length is num && width is num && factor != null) {
    return (length * factor, width * factor);
  }
  final cmLength = room['RoomLengthCm'], cmWidth = room['RoomWidthCm'];
  if (cmLength is num && cmWidth is num) return (cmLength / 100, cmWidth / 100);
  final inLength = room['RoomLengthIn'], inWidth = room['RoomWidthIn'];
  if (inLength is num && inWidth is num) {
    return (inLength * .0254, inWidth * .0254);
  }
  return null;
}

bool roomHasConvertibleUnits(Map<String, dynamic> room) =>
    roomSizeMetres(room) != null;

String roomDimensions(Map<String, dynamic> room, bool feet) {
  final size = roomSizeMetres(room);
  if (size != null) {
    final factor = feet ? 3.280839895 : 1.0;
    return '${(size.$1 * factor).toStringAsFixed(2)} × ${(size.$2 * factor).toStringAsFixed(2)} ${feet ? 'ft' : 'm'}';
  }
  return presentValue(room['RoomDimensions']) ??
      [
        presentValue(room['RoomLength']),
        presentValue(room['RoomWidth']),
      ].whereType<String>().join(' × ');
}
