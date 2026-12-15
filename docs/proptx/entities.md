# PropTx/AMP Entity Field Documentation

Generated from local JSON files `/tmp/opencode/proptx_metadata.json` and `/tmp/opencode/proptx_lookups.json`. No token or listing data included.

## Entities

- [Field](#field): 15 fields, keys=['FieldKey']
- [HistoryTransactional](#historytransactional): 26 fields, keys=['HistoryTransactionalKey']
- [Lookup](#lookup): 9 fields, keys=['LookupKey']
- [Media](#media): 31 fields, keys=['MediaKey']
- [Member](#member): 80 fields, keys=['MemberKey']
- [MemberRole](#memberrole): 7 fields, keys=['MemberRoleKey']
- [Office](#office): 56 fields, keys=['OfficeKey']
- [OpenHouse](#openhouse): 16 fields, keys=['OpenHouseKey']
- [Property](#property): 569 fields, keys=['ListingKey']
- [PropertyLandmark](#propertylandmark): 10 fields, keys=['LandmarkKey']
- [PropertyRooms](#propertyrooms): 30 fields, keys=['RoomKey']
- [Queue](#queue): 12 fields, keys=['QueueTransactionKey']
- [RelatedLookup](#relatedlookup): 3 fields, keys=['RelatedLookupKey']
- [VisualAttribute](#visualattribute): 8 fields, keys=['Id']

## Field

- Keys: `['FieldKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| FieldKey | Edm.String | True | 14 | Y |  |
| ResourceName | Edm.String | True | 100 |  |  |
| FieldName | Edm.String | True | 50 |  |  |
| DisplayName | Edm.String | True | 50 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Definition | Edm.String | True | 1000 |  |  |
| SimpleDataType | Edm.String | True | 50 |  |  |
| LookupName | Edm.String | True | 75 |  |  |
| SuggestedMaxLength | Edm.Int32 | True |  |  |  |
| SuggestedPrecision | Edm.Int32 | True |  |  |  |
| PrimaryKey | Edm.Boolean | True |  |  |  |
| Deprecated | Edm.Boolean | True |  |  |  |
| FieldStatus | Edm.String | True | 25 |  |  |
| StatusDate | Edm.DateTimeOffset | True |  |  |  |
| ReplacedByFieldKey | Edm.String | True | 14 |  |  |

## HistoryTransactional

- Keys: `['HistoryTransactionalKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| ChangedByMemberKey | Edm.String | True | 100 |  |  |
| ChangeType | Edm.String | True |  |  | ChangeType (20 values) |
| ClassName | Edm.String | True | 50 |  |  |
| FieldKey | Edm.String | True | 50 |  |  |
| FieldName | Edm.String | True | 50 |  |  |
| HistoryKey | Edm.String | True | 100 |  |  |
| HistoryStatus | Edm.String | True |  |  | HistoryStatus (3 values) |
| HistoryTransactionalKey | Edm.String | True | 100 | Y |  |
| ListingKey | Edm.String | True | 100 |  |  |
| MemberFullName | Edm.String | True | 100 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| NewLabel | Edm.String | True | 4096 |  |  |
| NewValue | Edm.String | True | 4096 |  |  |
| OriginatingSystemHistoryKey | Edm.String | True | 100 |  |  |
| OriginatingSystemId | Edm.String | True | 25 |  |  |
| OriginatingSystemName | Edm.String | True | 100 |  |  |
| PreviousLabel | Edm.String | True | 4096 |  |  |
| PreviousValue | Edm.String | True | 4096 |  |  |
| ResourceName | Edm.String | True | 50 |  |  |
| ResourceOrdinal | Edm.String | True | 25 |  |  |
| ResourceRecordKey | Edm.String | True | 100 |  |  |
| SourceSystemHistoryKey | Edm.String | True | 100 |  |  |
| SourceSystemId | Edm.String | True | 25 |  |  |
| SourceSystemName | Edm.String | True | 100 |  |  |
| StratusWho | Edm.String | True | 100 |  |  |
| SystemModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |

## Lookup

- Keys: `['LookupKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| LookupKey | Edm.String | True | 100 | Y |  |
| LookupName | Edm.String | True | 75 |  |  |
| LookupValue | Edm.String | True | 100 |  |  |
| LegacyODataValue | Edm.String | True | 100 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Order | Edm.Int32 | True |  |  |  |
| LookupStatus | Edm.String | True | 25 |  |  |
| StatusDate | Edm.DateTimeOffset | True |  |  |  |
| ReplacedByLookupKey | Edm.String | True | 14 |  |  |

## Media

- Keys: `['MediaKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| ChangedByMemberKey | Edm.String | True | 100 |  |  |
| ClassName | Edm.String | True |  |  | ClassName (values not fetched) |
| ImageHeight | Edm.Int32 | True |  |  |  |
| ImageOf | Edm.String | True |  |  | ImageOf (values not fetched) |
| ImageSizeDescription | Edm.String | True |  |  | ImageSizeDescription (6 values) |
| ImageWidth | Edm.Int32 | True |  |  |  |
| LongDescription | Edm.String | True | 1024 |  |  |
| MediaCategory | Edm.String | True |  |  | MediaCategory (9 values) |
| MediaHTML | Edm.String | True | 8500 |  |  |
| MediaKey | Edm.String | True | 100 | Y |  |
| MediaModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| MediaObjectID | Edm.String | True | 255 |  |  |
| MediaStatus | Edm.String | True |  |  | MediaStatus (values not fetched) |
| MediaType | Edm.String | True |  |  | MediaType (6 values) |
| MediaURL | Edm.String | True | 8000 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Order | Edm.Int32 | True |  |  |  |
| OriginalMediaName | Edm.String | True | 100 |  |  |
| OriginatingSystemID | Edm.String | True | 25 |  |  |
| OriginatingSystemMediaKey | Edm.String | True | 255 |  |  |
| OriginatingSystemName | Edm.String | True | 255 |  |  |
| Permission | Edm.String | True |  |  | Permission (values not fetched) |
| PreferredPhotoYN | Edm.Boolean | True |  |  |  |
| ResourceName | Edm.String | True |  |  | ResourceName (9 values) |
| ResourceRecordKey | Edm.String | True | 255 |  |  |
| ShortDescription | Edm.String | True | 50 |  |  |
| SourceSystemID | Edm.String | True | 25 |  |  |
| SourceSystemMediaKey | Edm.String | True | 255 |  |  |
| SourceSystemName | Edm.String | True | 255 |  |  |
| SystemModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Property | us.ampre.webapi.Property | True |  |  |  |

## Member

- Keys: `['MemberKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| AORMemberId | Edm.String | True | 100 |  |  |
| AreasServed | Edm.String | True | 1024 |  |  |
| BrokerInCharge | Edm.Boolean | True |  |  |  |
| Commercial | Edm.String | True | 255 |  |  |
| CompanyID | Edm.String | True | 255 |  |  |
| CompanyName | Edm.String | True | 255 |  |  |
| Comptroller | Edm.String | True | 255 |  |  |
| DisplayAddr | Edm.String | True | 255 |  |  |
| EmployerID | Edm.String | True | 255 |  |  |
| Gender | Edm.String | True | 255 |  |  |
| MainOfficeKey | Edm.String | True | 255 |  |  |
| Manager | Edm.String | True | 100 |  |  |
| ManagerInCharge | Edm.Boolean | True |  |  |  |
| Member800Phone | Edm.String | True | 255 |  |  |
| MemberAddress1 | Edm.String | True | 50 |  |  |
| MemberAORkey | Edm.String | True | 255 |  |  |
| MemberBio | Edm.String | True | 5000 |  |  |
| MemberBranchCode | Edm.String | True | 25 |  |  |
| MemberBrokerCode | Edm.String | True | 25 |  |  |
| MemberCity | Edm.String | True | 50 |  |  |
| MemberDesignation | Edm.String | True |  |  | MemberDesignation (values not fetched) |
| MemberDisplayName | Edm.String | True | 150 |  |  |
| MemberEmail | Edm.String | True | 80 |  |  |
| MemberFax | Edm.String | True | 16 |  |  |
| MemberFirstName | Edm.String | True | 50 |  |  |
| MemberFullName | Edm.String | True | 150 |  |  |
| MemberHomePhone | Edm.String | True | 16 |  |  |
| MemberInstagram | Edm.String | True | 2000 |  |  |
| MemberKey | Edm.String | True | 255 | Y |  |
| MemberLanguages | Edm.String | True |  |  | Languages (214 values) |
| MemberLastName | Edm.String | True | 50 |  |  |
| MemberLegacyAORkey | Edm.String | True | 255 |  |  |
| MemberLegacyKey | Edm.String | True | 255 |  |  |
| MemberLegacyNationalAssociationId | Edm.String | True | 25 |  |  |
| MemberLegalName | Edm.String | True | 150 |  |  |
| MemberLoginId | Edm.String | True | 25 |  |  |
| MemberMiddleName | Edm.String | True | 50 |  |  |
| MemberMlsId | Edm.String | True | 25 |  |  |
| MemberMobilePhone | Edm.String | True | 16 |  |  |
| MemberNationalAssociationId | Edm.String | True | 25 |  |  |
| MemberOtherPhone | Edm.String | True |  |  |  |
| MemberPostalCode | Edm.String | True | 10 |  |  |
| MemberPostalCodePlus4 | Edm.String | True | 4 |  |  |
| MemberPreferredPhone | Edm.String | True | 16 |  |  |
| MemberPreferredPhoneExt | Edm.String | True | 10 |  |  |
| MemberSpecialty | Edm.String | True |  |  | Specialty (34 values) |
| MemberStateLicense | Edm.String | True | 50 |  |  |
| MemberStateOrProvince | Edm.String | True |  |  | StateOrProvince (68 values) |
| MemberStatus | Edm.String | True |  |  | MemberStatus (2 values) |
| MemberType | Edm.String | True |  |  | MemberType (22 values) |
| MemberTypeCode | Edm.String | True | 100 |  |  |
| MemberTypeDesc | Edm.String | True |  |  | MemberTypeDesc (12 values) |
| MemberYouTube | Edm.String | True | 2000 |  |  |
| MLSChoice | Edm.String | True |  |  | MLSChoice (4 values) |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| NonPropTxLockboxUserBoard | Edm.String | True | 25 |  |  |
| NonPropTxLockboxUserBorEmail | Edm.String | True | 50 |  |  |
| NonPropTxLockboxUserBorMobile | Edm.String | True | 25 |  |  |
| NonPropTxLockboxUserBorName | Edm.String | True | 75 |  |  |
| NonPropTxLockboxUserOfficeName | Edm.String | True | 75 |  |  |
| OfficeKey | Edm.String | True | 255 |  |  |
| OfficeMlsId | Edm.String | True | 25 |  |  |
| OriginatingSystemID | Edm.String | True | 25 |  |  |
| OriginatingSystemMemberKey | Edm.String | True | 255 |  |  |
| OriginatingSystemName | Edm.String | True | 255 |  |  |
| PhotosChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| PrintViewPhone | Edm.String | True | 50 |  |  |
| Qualifier | Edm.String | True | 255 |  |  |
| SETimestamp | Edm.String | True | 255 |  |  |
| SocialMediaWebsiteUrlOrId | Edm.String | True | 1024 |  |  |
| SourceSystemID | Edm.String | True | 25 |  |  |
| SourceSystemMemberKey | Edm.String | True | 255 |  |  |
| SourceSystemName | Edm.String | True | 255 |  |  |
| Status | Edm.String | True | 100 |  |  |
| TorontoMLSName | Edm.String | True | 255 |  |  |
| TradeName | Edm.String | True | 255 |  |  |
| UID | Edm.String | True | 100 |  |  |
| WebFacebook | Edm.String | True | 255 |  |  |
| WebLinkedIn | Edm.String | True | 255 |  |  |
| WebTwitter | Edm.String | True | 255 |  |  |

## MemberRole

- Keys: `['MemberRoleKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| MemberRoleKey | Edm.String | True | 20 | Y |  |
| MemberKey | Edm.String | True | 100 |  |  |
| RoleName | Edm.String | True | 50 |  |  |
| Role | Edm.String | True | 50 |  |  |
| DataSource | Edm.String | True | 20 |  |  |
| CreateDate | Edm.DateTimeOffset | True |  |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |

## Office

- Keys: `['OfficeKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| Abbrev | Edm.String | True | 255 |  |  |
| AppointmentURL | Edm.String | True | 500 |  |  |
| BranchCode | Edm.String | True | 255 |  |  |
| BrokerCode | Edm.String | True | 255 |  |  |
| CompanyID | Edm.String | True | 255 |  |  |
| Country | Edm.String | True | 255 |  |  |
| DDFCREAID | Edm.String | True | 255 |  |  |
| Dist | Edm.String | True | 255 |  |  |
| FirmKey | Edm.String | True | 255 |  |  |
| Franchisor | Edm.String | True | 255 |  |  |
| IDX | Edm.String | True | 255 |  |  |
| IDXDTS | Edm.String | True | 255 |  |  |
| IDXOfficeParticipationYN | Edm.Boolean | True |  |  |  |
| MainOfficeKey | Edm.String | True | 255 |  |  |
| MainOfficeMlsId | Edm.String | True | 25 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| MuCode | Edm.String | True | 255 |  |  |
| Municipality | Edm.String | True | 255 |  |  |
| Office800Phone | Edm.String | True | 255 |  |  |
| OfficeAddress1 | Edm.String | True | 50 |  |  |
| OfficeAddress2 | Edm.String | True | 50 |  |  |
| OfficeAORkey | Edm.String | True | 255 |  |  |
| OfficeBrokerKey | Edm.String | True | 255 |  |  |
| OfficeCity | Edm.String | True | 50 |  |  |
| OfficeEmail | Edm.String | True | 80 |  |  |
| OfficeEmail2 | Edm.String | True | 255 |  |  |
| OfficeFax | Edm.String | True | 16 |  |  |
| OfficeFax2 | Edm.String | True | 255 |  |  |
| OfficeKey | Edm.String | True | 255 | Y |  |
| OfficeLegacyAORkey | Edm.String | True | 255 |  |  |
| OfficeManagerKey | Edm.String | True | 255 |  |  |
| OfficeMlsId | Edm.String | True | 25 |  |  |
| OfficeName | Edm.String | True | 255 |  |  |
| OfficeNationalAssociationId | Edm.String | True | 25 |  |  |
| OfficePhone | Edm.String | True | 16 |  |  |
| OfficePhone2 | Edm.String | True | 255 |  |  |
| OfficePhoneExt | Edm.String | True | 10 |  |  |
| OfficePostalCode | Edm.String | True | 10 |  |  |
| OfficePostalCodePlus4 | Edm.String | True | 4 |  |  |
| OfficeStateOrProvince | Edm.String | True |  |  | StateOrProvince (68 values) |
| OfficeStatus | Edm.String | True |  |  | OfficeStatus (2 values) |
| OfficeType | Edm.String | True |  |  | OfficeType (values not fetched) |
| OriginatingSystemID | Edm.String | True | 25 |  |  |
| OriginatingSystemName | Edm.String | True | 255 |  |  |
| OriginatingSystemOfficeKey | Edm.String | True | 255 |  |  |
| PhotosChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Qualifier | Edm.String | True | 255 |  |  |
| ShippingNote | Edm.String | True | 255 |  |  |
| SourceSystemID | Edm.String | True | 25 |  |  |
| SourceSystemName | Edm.String | True | 255 |  |  |
| SourceSystemOfficeKey | Edm.String | True | 255 |  |  |
| Status | Edm.String | True | 255 |  |  |
| WebFacebook | Edm.String | True | 255 |  |  |
| WebLinkedIn | Edm.String | True | 255 |  |  |
| Website | Edm.String | True | 255 |  |  |
| WebTwitter | Edm.String | True | 255 |  |  |

## OpenHouse

- Keys: `['OpenHouseKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| ListingKey | Edm.String | True | 255 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| OpenHouseDate | Edm.Date | True |  |  |  |
| OpenHouseEndTime | Edm.DateTimeOffset | True |  |  |  |
| OpenHouseFormat | Edm.String | True |  |  | OpenHouseFormat (2 values) |
| OpenHouseId | Edm.String | True | 255 |  |  |
| OpenHouseKey | Edm.String | True | 255 | Y |  |
| OpenHouseRemarks | Edm.String | True | 500 |  |  |
| OpenHouseStartTime | Edm.DateTimeOffset | True |  |  |  |
| OpenHouseStatus | Edm.String | True |  |  | OpenHouseStatus (3 values) |
| OpenHouseType | Edm.String | True |  |  | OpenHouseType (3 values) |
| OpenHouseURL | Edm.String | True | 1024 |  |  |
| OriginalEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| OriginatingSystemID | Edm.String | True | 25 |  |  |
| OriginatingSystemKey | Edm.String | True | 255 |  |  |
| Property | us.ampre.webapi.Property | True |  |  |  |

## Property

- Keys: `['ListingKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| AboveGradeFinishedArea | Edm.Double | True |  |  |  |
| AboveGradeFinishedAreaSource | Edm.String | True |  |  | AreaSource (9 values) |
| AboveGradeFinishedAreaSourceOther | Edm.String | True |  |  |  |
| AboveGradeFinishedAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| AccessibilityFeatures | Edm.String | True |  |  | AccessibilityFeatures (40 values) |
| AccessToProperty | Edm.String | True |  |  | AccessToProperty (21 values) |
| AddChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| AdditionalMonthlyFee | Edm.Double | True |  |  |  |
| AdditionalMonthlyFeeFrequency | Edm.String | True |  |  | AdditionalMonthlyFeeFrequency (1 values) |
| AdditionalPicturesUrl | Edm.String | True | 200 |  |  |
| AdjustedHSTRebateYN | Edm.Boolean | True |  |  |  |
| AlternateFeatureSheet | Edm.String | True | 200 |  |  |
| AlternativePower | Edm.String | True |  |  | AlternativePower (10 values) |
| Amps | Edm.Int32 | True |  |  |  |
| ApartmentNumber | Edm.String | True | 100 |  |  |
| ApproximateAge | Edm.String | True |  |  | ApproximateAge (9 values) |
| ArchitecturalStyle | Edm.String | True |  |  | ArchitecturalStyle (28 values) |
| AssessmentYear | Edm.Int32 | True |  |  |  |
| AssignmentYN | Edm.Boolean | True |  |  |  |
| AssociationAmenities | Edm.String | True |  |  | AssociationAmenities (35 values) |
| AssociationFee | Edm.Double | True |  |  |  |
| AssociationFeeFrequency | Edm.String | True |  |  | FeeFrequency (3 values) |
| AssociationFeeIncludes | Edm.String | True |  |  | AssociationFeeIncludes (12 values) |
| AssociationName | Edm.String | True | 50 |  |  |
| AssociationYN | Edm.Boolean | True |  |  |  |
| AttachedGarageYN | Edm.Boolean | True |  |  |  |
| BackOnMarketEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| BalconyType | Edm.String | True |  |  | BalconyType (6 values) |
| Basement | Edm.String | True |  |  | Basement (19 values) |
| BasementYN | Edm.Boolean | True |  |  |  |
| BathroomsTotalInteger | Edm.Int32 | True |  |  |  |
| BaySizeLengthFeet | Edm.Int32 | True |  |  |  |
| BaySizeLengthInches | Edm.Int32 | True |  |  |  |
| BaySizeWidthFeet | Edm.Int32 | True |  |  |  |
| BaySizeWidthInches | Edm.Int32 | True |  |  |  |
| BedroomsAboveGrade | Edm.Int32 | True |  |  |  |
| BedroomsBelowGrade | Edm.Int32 | True |  |  |  |
| BedroomsTotal | Edm.Int32 | True |  |  |  |
| BelowGradeFinishedArea | Edm.Double | True |  |  |  |
| BelowGradeFinishedAreaSource | Edm.String | True |  |  | AreaSource (9 values) |
| BelowGradeFinishedAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| BoardPropertyType | Edm.String | True |  |  | BoardPropertyType (3 values) |
| BrokerFaxNumber | Edm.String | True | 100 |  |  |
| BuilderName | Edm.String | True | 50 |  |  |
| BuildingAreaSource | Edm.String | True |  |  | AreaSource (9 values) |
| BuildingAreaTotal | Edm.Double | True |  |  |  |
| BuildingAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| BuildingName | Edm.String | True | 100 |  |  |
| BusinessName | Edm.String | True | 255 |  |  |
| BusinessType | Edm.String | True |  |  | BusinessType (272 values) |
| BuyerAgentFullName | Edm.String | True | 150 |  |  |
| BuyerAgentKey | Edm.String | True | 255 |  |  |
| BuyerOfficeKey | Edm.String | True | 255 |  |  |
| BuyerOfficeName | Edm.String | True | 255 |  |  |
| BuyOptionYN | Edm.Boolean | True |  |  |  |
| CableYNA | Edm.String | True |  |  | YesNoAvailable (3 values) |
| CarportSpaces | Edm.Double | True |  |  |  |
| CDOMReplication | Edm.Int32 | True |  |  |  |
| CDOMReplicationDate | Edm.Date | True |  |  |  |
| CDOMReplicationIncreasingYN | Edm.Boolean | True |  |  |  |
| CentralVacuumYN | Edm.Boolean | True |  |  |  |
| ChangedByMemberKey | Edm.String | True | 100 |  |  |
| ChannelName | Edm.String | True | 40 |  |  |
| ChattelsYN | Edm.Boolean | True |  |  |  |
| City | Edm.String | True |  |  | City (734 values) |
| CityCode | Edm.String | True |  |  | CityCode (678 values) |
| CityRegion | Edm.String | True | 150 |  |  |
| CityRegionCode | Edm.String | True |  |  | CityRegionCode (2328 values) |
| ClearHeightFeet | Edm.Int32 | True |  |  |  |
| ClearHeightInches | Edm.Int32 | True |  |  |  |
| CloseDate | Edm.Date | True |  |  |  |
| CloseDateHold | Edm.Date | True |  |  |  |
| ClosePrice | Edm.Double | True |  |  |  |
| ClosePriceHold | Edm.Double | True |  |  |  |
| ClosePriceRebateAdjusted | Edm.Double | True |  |  |  |
| CoBuyerAgent3Email | Edm.String | True | 255 |  |  |
| CoBuyerAgent3FullName | Edm.String | True | 255 |  |  |
| CoBuyerAgent3PreferredPhone | Edm.String | True | 16 |  |  |
| CoBuyerAgent4Email | Edm.String | True | 255 |  |  |
| CoBuyerAgent4FullName | Edm.String | True | 255 |  |  |
| CoBuyerAgent4PreferredPhone | Edm.String | True | 16 |  |  |
| CoBuyerAgentEmail | Edm.String | True | 80 |  |  |
| CoBuyerAgentFullName | Edm.String | True | 150 |  |  |
| CoBuyerAgentKey | Edm.String | True | 255 |  |  |
| CoBuyerAgentKey3 | Edm.String | True | 255 |  |  |
| CoBuyerAgentKey4 | Edm.String | True | 255 |  |  |
| CoBuyerAgentPreferredPhone | Edm.String | True | 16 |  |  |
| CoBuyerOfficeKey | Edm.String | True | 255 |  |  |
| CoBuyerOfficeKey3 | Edm.String | True | 255 |  |  |
| CoBuyerOfficeKey4 | Edm.String | True | 255 |  |  |
| CoBuyerOfficeName | Edm.String | True | 255 |  |  |
| CoBuyerOfficeName3 | Edm.String | True | 255 |  |  |
| CoBuyerOfficeName4 | Edm.String | True | 155 |  |  |
| CoListAgent3Email | Edm.String | True | 80 |  |  |
| CoListAgent3FullName | Edm.String | True | 255 |  |  |
| CoListAgent3Key | Edm.String | True | 255 |  |  |
| CoListAgent3PreferredPhone | Edm.String | True | 16 |  |  |
| CoListAgent4Email | Edm.String | True | 80 |  |  |
| CoListAgent4FullName | Edm.String | True | 255 |  |  |
| CoListAgent4Key | Edm.String | True | 255 |  |  |
| CoListAgent4PreferredPhone | Edm.String | True | 16 |  |  |
| CoListAgentAOR | Edm.String | True |  |  | AOR (72 values) |
| CoListAgentDirectPhone | Edm.String | True | 16 |  |  |
| CoListAgentEmail | Edm.String | True | 80 |  |  |
| CoListAgentFullName | Edm.String | True | 150 |  |  |
| CoListAgentKey | Edm.String | True | 255 |  |  |
| CoListAgentPreferredPhone | Edm.String | True | 16 |  |  |
| CoListOfficeKey | Edm.String | True | 255 |  |  |
| CoListOfficeKey3 | Edm.String | True | 255 |  |  |
| CoListOfficeKey4 | Edm.String | True | 255 |  |  |
| CoListOfficeName | Edm.String | True | 255 |  |  |
| CoListOfficeName3 | Edm.String | True | 255 |  |  |
| CoListOfficeName4 | Edm.String | True | 255 |  |  |
| CoListOfficePhone | Edm.String | True | 16 |  |  |
| CommercialCondoFee | Edm.Double | True |  |  |  |
| CommercialCondoFeeFrequency | Edm.String | True |  |  | CommercialCondoFeeFrequency (1 values) |
| CommonAreaUpcharge | Edm.Int32 | True |  |  |  |
| CommunityFeatures | Edm.String | True |  |  | CommunityFeatures (10 values) |
| ConditionalExpiryDate | Edm.Date | True |  |  |  |
| ConditionOfSale | Edm.String | True | 100 |  |  |
| CondoCorpNumber | Edm.Int32 | True |  |  |  |
| ConstructionMaterials | Edm.String | True |  |  | ConstructionMaterials (21 values) |
| ContactAfterExpiryYN | Edm.Boolean | True |  |  |  |
| ContractStatus | Edm.String | True |  |  | ContractStatus (3 values) |
| Cooling | Edm.String | True |  |  | Cooling (9 values) |
| CoolingYN | Edm.Boolean | True |  |  |  |
| Country | Edm.String | True |  |  | Country (2 values) |
| CountyOrParish | Edm.String | True |  |  | CountyOrParish (56 values) |
| CountyOrParishCode | Edm.String | True |  |  | CountyOrParishCode (54 values) |
| CoveredSpaces | Edm.Double | True |  |  |  |
| CraneYN | Edm.Boolean | True |  |  |  |
| CreateDate | Edm.DateTimeOffset | True |  |  |  |
| CreatedInAmp | Edm.Boolean | True |  |  |  |
| CreditCheckYN | Edm.Boolean | True |  |  |  |
| CrossStreet | Edm.String | True | 1024 |  |  |
| CumulativeDaysOnMarket | Edm.Int32 | True |  |  |  |
| DaysOnMarket | Edm.Int32 | True |  |  |  |
| DDFYN | Edm.Boolean | True |  |  |  |
| DealFellThroughEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| DenFamilyroomYN | Edm.Boolean | True |  |  |  |
| DepositRequired | Edm.Boolean | True |  |  |  |
| DevelopmentChargesPaid | Edm.String | True |  |  | DevelopmentChargesPaid (5 values) |
| DirectionFaces | Edm.String | True |  |  | DirectionFaces (5 values) |
| Directions | Edm.String | True | 1024 |  |  |
| DirectloadYN | Edm.Boolean | True |  |  |  |
| DiscloseAfterClosingDate | Edm.String | True | 100 |  |  |
| Disclosures | Edm.String | True |  |  | Disclosures (14 values) |
| DockingType | Edm.String | True |  |  | DockingType (5 values) |
| DocumentsChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| DOMReplication | Edm.Int32 | True |  |  |  |
| DOMReplicationDate | Edm.Date | True |  |  |  |
| DOMReplicationIncreasingYN | Edm.Boolean | True |  |  |  |
| DoNotDiscloseUntilClosingYN | Edm.Boolean | True |  |  |  |
| DoubleManShippingDoors | Edm.Int32 | True |  |  |  |
| DoubleManShippingDoorsHeightFeet | Edm.Int32 | True |  |  |  |
| DoubleManShippingDoorsHeightInches | Edm.Int32 | True |  |  |  |
| DoubleManShippingDoorsWidthFeet | Edm.Int32 | True |  |  |  |
| DoubleManShippingDoorsWidthInches | Edm.Int32 | True |  |  |  |
| DraftKey | Edm.String | True | 50 |  |  |
| DriveInLevelShippingDoors | Edm.Int32 | True |  |  |  |
| DriveInLevelShippingDoorsHeightFeet | Edm.Int32 | True |  |  |  |
| DriveInLevelShippingDoorsHeightInches | Edm.Int32 | True |  |  |  |
| DriveInLevelShippingDoorsWidthFeet | Edm.Int32 | True |  |  |  |
| DriveInLevelShippingDoorsWidthInches | Edm.Int32 | True |  |  |  |
| DuplicateListingYN | Edm.Boolean | True |  |  |  |
| DuplicateOfListingKey | Edm.String | True | 100 |  |  |
| ElectricExpense | Edm.Double | True |  |  |  |
| ElectricOnPropertyYN | Edm.Boolean | True |  |  |  |
| ElectricYNA | Edm.String | True |  |  | YesNoAvailable (3 values) |
| ElevatorType | Edm.String | True |  |  | ElevatorType (4 values) |
| ElevatorYN | Edm.Boolean | True |  |  |  |
| EmploymentLetterYN | Edm.Boolean | True |  |  |  |
| EnergyCertificate | Edm.Boolean | True |  |  |  |
| EnsuiteLaundryYN | Edm.Boolean | True |  |  |  |
| EscapeClauseHours | Edm.String | True | 100 |  |  |
| EscapeClauseYN | Edm.Boolean | True |  |  |  |
| EstimatedInventoryValueAtCost | Edm.Double | True |  |  |  |
| Exclusions | Edm.String | True | 1024 |  |  |
| ExerciseRoomGym | Edm.String | True |  |  | ExerciseRoomGym (4 values) |
| Expenses | Edm.String | True |  |  | Expenses (2 values) |
| ExpirationDate | Edm.Date | True |  |  |  |
| Exposure | Edm.String | True |  |  | Exposure (11 values) |
| ExtensionEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| ExteriorFeatures | Edm.String | True |  |  | ExteriorFeatures (25 values) |
| FarmFeatures | Edm.String | True |  |  | FarmFeatures (24 values) |
| FarmType | Edm.String | True |  |  | FarmType (34 values) |
| FinancialStatementAvailableYN | Edm.Boolean | True |  |  |  |
| FireplaceFeatures | Edm.String | True |  |  | FireplaceFeatures (14 values) |
| FireplacesTotal | Edm.Int32 | True |  |  |  |
| FireplaceYN | Edm.Boolean | True |  |  |  |
| FoundationDetails | Edm.String | True |  |  | FoundationDetails (18 values) |
| FractionalOwnershipYN | Edm.Boolean | True |  |  |  |
| FranchiseYN | Edm.Boolean | True |  |  |  |
| FreestandingYN | Edm.Boolean | True |  |  |  |
| FrontageLength | Edm.String | True | 255 |  |  |
| Furnished | Edm.String | True |  |  | Furnished (4 values) |
| GarageParkingSpaces | Edm.String | True | 100 |  |  |
| GarageType | Edm.String | True |  |  | GarageType (23 values) |
| GarageYN | Edm.Boolean | True |  |  |  |
| GasYNA | Edm.String | True |  |  | YesNoAvailable (3 values) |
| GeoCodeSyndication | Edm.Boolean | True |  |  |  |
| GeoLocationType | Edm.String | True | 50 |  |  |
| GeoMovement | Edm.Double | True |  |  |  |
| GeoSource | Edm.String | True | 50 |  |  |
| GradeLevelShippingDoors | Edm.Int32 | True |  |  |  |
| GradeLevelShippingDoorsHeightFeet | Edm.Int32 | True |  |  |  |
| GradeLevelShippingDoorsHeightInches | Edm.Int32 | True |  |  |  |
| GradeLevelShippingDoorsWidthFeet | Edm.Int32 | True |  |  |  |
| GradeLevelShippingDoorsWidthInches | Edm.Int32 | True |  |  |  |
| GreenCertificationLevel | Edm.String | True | 100 |  |  |
| GreenPropertyInformationStatement | Edm.Boolean | True |  |  |  |
| GrossRevenue | Edm.Double | True |  |  |  |
| HandicappedEquippedYN | Edm.Boolean | True |  |  |  |
| HasDuplicateYN | Edm.Boolean | True |  |  |  |
| HeatingExpenses | Edm.Double | True |  |  |  |
| HeatingYN | Edm.Boolean | True |  |  |  |
| HeatSource | Edm.String | True |  |  | HeatSource (9 values) |
| HeatSourceMulti | Edm.String | True |  |  | HeatSource (9 values) |
| HeatType | Edm.String | True |  |  | HeatType (22 values) |
| HeatTypeMulti | Edm.String | True |  |  | HeatType (22 values) |
| HoldoverDays | Edm.Int32 | True |  |  |  |
| HoursDaysOfOperation | Edm.String | True |  |  | HoursDaysOfOperation (8 values) |
| HoursDaysOfOperationDescription | Edm.String | True | 255 |  |  |
| HSTApplication | Edm.String | True |  |  | HSTApplication (7 values) |
| ImportTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Inclusions | Edm.String | True | 1024 |  |  |
| IndustrialArea | Edm.Double | True |  |  |  |
| IndustrialAreaCode | Edm.String | True |  |  | IndustrialAreaCode (5 values) |
| InsuranceExpense | Edm.Double | True |  |  |  |
| InteriorFeatures | Edm.String | True |  |  | InteriorFeatures (49 values) |
| InternetAddressDisplayYN | Edm.Boolean | True |  |  |  |
| InternetEntireListingDisplayYN | Edm.Boolean | True |  |  |  |
| IslandYN | Edm.Boolean | True |  |  |  |
| KitchensAboveGrade | Edm.Int32 | True |  |  |  |
| KitchensBelowGrade | Edm.Int32 | True |  |  |  |
| KitchensTotal | Edm.Int32 | True |  |  |  |
| LandLeaseAmountFrequency | Edm.String | True |  |  | FeeFrequency (3 values) |
| LandLeaseExpirationDate | Edm.Date | True |  |  |  |
| LandLeaseYN | Edm.Boolean | True |  |  |  |
| LandRegistryOffice | Edm.String | True |  |  | LRO (53 values) |
| Latitude | Edm.Double | True |  |  |  |
| LaundryFeatures | Edm.String | True |  |  | LaundryFeatures (26 values) |
| LaundryLevel | Edm.String | True |  |  | LaundryLevel (3 values) |
| LeaseAgreementYN | Edm.Boolean | True |  |  |  |
| LeaseAmount | Edm.Double | True |  |  |  |
| LeasedConditionalEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| LeasedEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| LeasedLandFee | Edm.Double | True |  |  |  |
| LeasedTerms | Edm.String | True | 100 |  |  |
| LeaseTerm | Edm.String | True |  |  | LeaseTerm (6 values) |
| LeaseToOwnEquipment | Edm.String | True |  |  | LeaseToOwnEquipment (9 values) |
| LegalApartmentNumber | Edm.String | True | 100 |  |  |
| LegalStories | Edm.String | True | 10 |  |  |
| LinkProperty | Edm.String | True | 100 |  |  |
| LinkYN | Edm.Boolean | True |  |  |  |
| LiquorLicenseYN | Edm.Boolean | True |  |  |  |
| ListAgentAOR | Edm.String | True |  |  | AOR (72 values) |
| ListAgentDirectPhone | Edm.String | True | 16 |  |  |
| ListAgentEmail | Edm.String | True | 80 |  |  |
| ListAgentFullName | Edm.String | True | 150 |  |  |
| ListAgentKey | Edm.String | True | 255 |  |  |
| ListAgentOfficePhone | Edm.String | True | 16 |  |  |
| ListAOR | Edm.String | True |  |  | AOR (72 values) |
| ListingComments | Edm.String | True | 100 |  |  |
| ListingContractDate | Edm.Date | True |  |  |  |
| ListingId | Edm.String | True | 255 |  |  |
| ListingKey | Edm.String | True | 255 | Y |  |
| ListOfficeAOR | Edm.String | True |  |  | AOR (72 values) |
| ListOfficeFax | Edm.String | True | 16 |  |  |
| ListOfficeKey | Edm.String | True | 255 |  |  |
| ListOfficeName | Edm.String | True | 255 |  |  |
| ListOfficePhone | Edm.String | True | 16 |  |  |
| ListPrice | Edm.Double | True |  |  |  |
| ListPriceRebateAdjusted | Edm.Double | True |  |  |  |
| ListPriceUnit | Edm.String | True |  |  | ListPriceUnit (14 values) |
| LivingAreaRange | Edm.String | True |  |  | LivingAreaRange (32 values) |
| LivingAreaSource | Edm.String | True |  |  | AreaSource (9 values) |
| LivingAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| LocalImprovements | Edm.Boolean | True |  |  |  |
| LocalImprovementsComments | Edm.String | True | 250 |  |  |
| Locker | Edm.String | True |  |  | Locker (8 values) |
| LockerLevel | Edm.String | True | 100 |  |  |
| LockerNumber | Edm.String | True | 100 |  |  |
| LockerUnit | Edm.String | True | 100 |  |  |
| Longitude | Edm.Double | True |  |  |  |
| LotDepth | Edm.Double | True |  |  |  |
| LotDimensionsSource | Edm.String | True |  |  | LotDimensionsSource (1 values) |
| LotFeatures | Edm.String | True |  |  | LotFeatures (1 values) |
| LotIrregularities | Edm.String | True | 100 |  |  |
| LotShape | Edm.String | True |  |  | LotShape (6 values) |
| LotSizeArea | Edm.Double | True |  |  |  |
| LotSizeAreaUnits | Edm.String | True | 30 |  |  |
| LotSizeDimensions | Edm.String | True | 150 |  |  |
| LotSizeRangeAcres | Edm.String | True |  |  | LotSizeRangeAcres (11 values) |
| LotSizeSource | Edm.String | True |  |  | LotSizeSource (4 values) |
| LotSizeUnits | Edm.String | True |  |  | LotSizeUnits (4 values) |
| LotType | Edm.String | True |  |  | LotType (4 values) |
| LotWidth | Edm.Double | True |  |  |  |
| MainLevelBathrooms | Edm.Int32 | True |  |  |  |
| MainLevelBedrooms | Edm.Int32 | True |  |  |  |
| MainOfficeKey | Edm.String | True | 255 |  |  |
| MaintenanceExpense | Edm.Double | True |  |  |  |
| MajorChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| MapColumn | Edm.Int32 | True |  |  |  |
| MapOldColumn | Edm.String | True | 100 |  |  |
| MapOldPage | Edm.String | True | 100 |  |  |
| MapOldRow | Edm.String | True | 100 |  |  |
| MapPage | Edm.String | True | 100 |  |  |
| MapRow | Edm.String | True | 100 |  |  |
| MapURL | Edm.String | True | 8000 |  |  |
| MaximumRentalMonthsTerm | Edm.Int32 | True |  |  |  |
| MediaChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| MediaListingKey | Edm.String | True | 255 |  |  |
| MinimumRentalTermMonths | Edm.Int32 | True |  |  |  |
| MLSAreaDistrictOldZone | Edm.String | True | 100 |  |  |
| MLSAreaDistrictToronto | Edm.String | True | 100 |  |  |
| MLSAreaMunicipalityDistrict | Edm.String | True | 100 |  |  |
| MlsStatus | Edm.String | True |  |  | MlsStatus (18 values) |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| MortgageComment | Edm.String | True | 140 |  |  |
| MUI | Edm.String | True | 100 |  |  |
| NetOperatingIncome | Edm.Double | True |  |  |  |
| NewConstructionYN | Edm.Boolean | True |  |  |  |
| NoARNAvailableYN | Edm.Boolean | True |  |  |  |
| NoARNReason | Edm.String | True |  |  | NoPINARNReason (10 values) |
| NoPINAvailableYN | Edm.Boolean | True |  |  |  |
| NoPINReason | Edm.String | True |  |  | NoPINARNReason (10 values) |
| NumberOfFullTimeEmployees | Edm.Int32 | True |  |  |  |
| NumberOfKitchens | Edm.String | True | 100 |  |  |
| NumberSharesPercent | Edm.String | True | 25 |  |  |
| OccupantType | Edm.String | True |  |  | OccupantType (5 values) |
| OfferRemarks | Edm.String | True | 500 |  |  |
| OfficeApartmentArea | Edm.Double | True |  |  |  |
| OfficeApartmentAreaUnit | Edm.String | True |  |  | OfficeApartmentAreaUnit (5 values) |
| OldPhotoInstructions | Edm.String | True | 100 |  |  |
| OpenHouseDate | Edm.Date | True |  |  |  |
| OpenHouseEndTime | Edm.DateTimeOffset | True |  |  |  |
| OpenHouseNotes | Edm.String | True | 20 |  |  |
| OpenHouseRemarks | Edm.String | True | 500 |  |  |
| OpenHouseStartTime | Edm.DateTimeOffset | True |  |  |  |
| OperatingExpense | Edm.Double | True |  |  |  |
| OriginalEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| OriginalListPrice | Edm.Double | True |  |  |  |
| OriginalListPriceUnit | Edm.String | True |  |  | OriginalListPriceUnit (14 values) |
| OriginatingSystemID | Edm.String | True | 25 |  |  |
| OriginatingSystemKey | Edm.String | True | 255 |  |  |
| OriginatingSystemName | Edm.String | True | 255 |  |  |
| OtherArea | Edm.Double | True |  |  |  |
| OtherAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| OtherExpense | Edm.Double | True |  |  |  |
| OtherStructures | Edm.String | True |  |  | OtherStructures (31 values) |
| OutOfAreaMunicipality | Edm.String | True | 100 |  |  |
| OutsideStorageYN | Edm.Boolean | True |  |  |  |
| OwnerName | Edm.String | True | 200 |  |  |
| ParcelNumber | Edm.String | True | 50 |  |  |
| ParcelNumber2 | Edm.Int32 | True |  |  |  |
| ParcelOfTiedLand | Edm.String | True |  |  | ParcelOfTiedLand (2 values) |
| ParkingFeatures | Edm.String | True |  |  | ParkingFeatures (24 values) |
| ParkingLevelUnit1 | Edm.String | True | 100 |  |  |
| ParkingLevelUnit2 | Edm.String | True | 100 |  |  |
| ParkingMonthlyCost | Edm.Double | True |  |  |  |
| ParkingSpaces | Edm.Int32 | True |  |  |  |
| ParkingSpot1 | Edm.String | True | 100 |  |  |
| ParkingSpot2 | Edm.String | True | 100 |  |  |
| ParkingTotal | Edm.Double | True |  |  |  |
| ParkingType1 | Edm.String | True |  |  | ParkingType (8 values) |
| ParkingType2 | Edm.String | True |  |  | ParkingType (8 values) |
| PaymentFrequency | Edm.String | True |  |  | PaymentFrequency (4 values) |
| PaymentMethod | Edm.String | True |  |  | PaymentMethod (4 values) |
| PercentBuilding | Edm.String | True | 100 |  |  |
| PercentListPrice | Edm.String | True | 100 |  |  |
| PercentRent | Edm.Double | True |  |  |  |
| PermissionToContactListingBrokerToAdvertise | Edm.Boolean | True |  |  |  |
| PetsAllowed | Edm.String | True |  |  | PetsAllowed (5 values) |
| PhasedInTaxAssessedValue | Edm.Double | True |  |  |  |
| PhotosChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| PictureYN | Edm.Boolean | True |  |  |  |
| PoolFeatures | Edm.String | True |  |  | PoolFeatures (12 values) |
| PortionLeaseComments | Edm.String | True | 500 |  |  |
| PortionPropertyLease | Edm.String | True |  |  | PortionPropertyLease (8 values) |
| PossessionDate | Edm.Date | True |  |  |  |
| PossessionDetails | Edm.String | True | 100 |  |  |
| PossessionType | Edm.String | True |  |  | PossessionType (7 values) |
| PostalCode | Edm.String | True | 10 |  |  |
| PreviousListPrice | Edm.Double | True |  |  |  |
| PriceChangeTimestamp | Edm.DateTimeOffset | True |  |  |  |
| PriorMlsStatus | Edm.String | True |  |  | MlsStatus (18 values) |
| PriorPriceCode | Edm.String | True |  |  | PriorPriceCode (14 values) |
| PriorPriceCodeStatus | Edm.String | True |  |  | MlsStatus (18 values) |
| PrivateEntranceYN | Edm.Boolean | True |  |  |  |
| PrivateRemarks | Edm.String | True | 4000 |  |  |
| ProfessionalManagementExpense | Edm.Double | True |  |  |  |
| PropertyAttachedYN | Edm.Boolean | True |  |  |  |
| PropertyFeatures | Edm.String | True |  |  | PropertyFeatures (37 values) |
| PropertyManagementCompany | Edm.String | True | 100 |  |  |
| PropertySubType | Edm.String | True |  |  | PropertySubType (42 values) |
| PropertyType | Edm.String | True |  |  | PropertyType (3 values) |
| PropertyUse | Edm.String | True |  |  | PropertyUse (41 values) |
| PublicRemarks | Edm.String | True | 4000 |  |  |
| PublicRemarksExtras | Edm.String | True | 240 |  |  |
| PurchaseContractDate | Edm.Date | True |  |  |  |
| Rail | Edm.String | True |  |  | Rail (3 values) |
| ReasonNoTaxesAssessed | Edm.String | True |  |  | ReasonNoTaxesAssessed (4 values) |
| RecreationRoomYN | Edm.Boolean | True |  |  |  |
| ReferencesRequiredYN | Edm.Boolean | True |  |  |  |
| RentalApplicationYN | Edm.Boolean | True |  |  |  |
| RentalItems | Edm.String | True | 250 |  |  |
| RentalItemsMonthlyCost | Edm.String | True | 250 |  |  |
| RentIncludes | Edm.String | True |  |  | RentIncludes (24 values) |
| RetailArea | Edm.Double | True |  |  |  |
| RetailAreaCode | Edm.String | True |  |  | RetailAreaCode (5 values) |
| RoadAccessFee | Edm.Double | True |  |  |  |
| RollNumber | Edm.String | True | 15 |  |  |
| Roof | Edm.String | True |  |  | Roof (18 values) |
| RoomHeight | Edm.Double | True |  |  |  |
| RoomsAboveGrade | Edm.Int32 | True |  |  |  |
| RoomsBelowGrade | Edm.Int32 | True |  |  |  |
| RoomsTotal | Edm.Int32 | True |  |  |  |
| RoomType | Edm.String | True |  |  | RoomType (40 values) |
| RuralUtilities | Edm.String | True |  |  | RuralUtilities (23 values) |
| SalesBrochureUrl | Edm.String | True | 255 |  |  |
| SaunaYN | Edm.Boolean | True |  |  |  |
| SeasonalDwelling | Edm.Boolean | True |  |  |  |
| SeatingCapacity | Edm.Int32 | True |  |  |  |
| SecurityFeatures | Edm.String | True |  |  | SecurityFeatures (15 values) |
| SeniorCommunityYN | Edm.Boolean | True |  |  |  |
| Sewage | Edm.String | True |  |  | Sewage (6 values) |
| Sewer | Edm.String | True |  |  | Sewer (13 values) |
| SewerYNA | Edm.String | True |  |  | YesNoAvailable (3 values) |
| Shoreline | Edm.String | True |  |  | Shoreline (13 values) |
| ShorelineAllowance | Edm.String | True |  |  | ShorelineAllowance (5 values) |
| ShorelineExposure | Edm.String | True |  |  | ShorelineExposure (9 values) |
| ShorelineExposureMulti | Edm.String | True |  |  | ShorelineExposure (9 values) |
| ShowingAppointments | Edm.String | True | 250 |  |  |
| ShowingRequirements | Edm.String | True |  |  | ShowingRequirements (6 values) |
| SignOnPropertyYN | Edm.Boolean | True |  |  |  |
| SoilTest | Edm.String | True |  |  | SoilTest (6 values) |
| SoilType | Edm.String | True |  |  | SoilType (12 values) |
| SoldArea | Edm.String | True | 100 |  |  |
| SoldAreaCode | Edm.String | True |  |  | SoldAreaCode (6 values) |
| SoldAreaUnits | Edm.String | True |  |  | SoldAreaUnits (14 values) |
| SoldAreaUnitsHold | Edm.String | True |  |  | SoldAreaUnits (14 values) |
| SoldConditionalEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| SoldEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| SoundBiteUrl | Edm.String | True | 100 |  |  |
| SourceSystemID | Edm.String | True | 25 |  |  |
| SourceSystemName | Edm.String | True | 255 |  |  |
| SpaYN | Edm.Boolean | True |  |  |  |
| SpecialDesignation | Edm.String | True |  |  | SpecialDesignation (7 values) |
| SquareFootSource | Edm.String | True | 150 |  |  |
| SquashRacquet | Edm.String | True |  |  | SquashRacquet (4 values) |
| StaffComments | Edm.String | True | 100 |  |  |
| StandardStatus | Edm.String | True |  |  | StandardStatus (8 values) |
| StateOrProvince | Edm.String | True |  |  | StateOrProvince (68 values) |
| StatisCauseInternal | Edm.String | True | 100 |  |  |
| Status_aur | Edm.String | True | 100 |  |  |
| StatusCertificateYN | Edm.Boolean | True |  |  |  |
| StreetDirPrefix | Edm.String | True |  |  | StreetDirection (8 values) |
| StreetDirSuffix | Edm.String | True |  |  | StreetDirection (8 values) |
| StreetName | Edm.String | True | 50 |  |  |
| StreetNumber | Edm.String | True | 25 |  |  |
| StreetSuffix | Edm.String | True |  |  | StreetSuffix (85 values) |
| StreetSuffixCode | Edm.String | True | 100 |  |  |
| StructureType | Edm.String | True |  |  | StructureType (8 values) |
| SurveyAvailableYN | Edm.Boolean | True |  |  |  |
| SurveyType | Edm.String | True |  |  | SurveyType (5 values) |
| SurveyYear | Edm.Int32 | True |  |  |  |
| SuspendedDate | Edm.Date | True |  |  |  |
| SuspendedEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| SystemModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| SystemRemarks | Edm.String | True | 10000 |  |  |
| TaxAnnualAmount | Edm.Double | True |  |  |  |
| TaxAssessedValue | Edm.Int32 | True |  |  |  |
| TaxBookNumber | Edm.String | True | 25 |  |  |
| TaxesAssessedYN | Edm.Boolean | True |  |  |  |
| TaxesExpense | Edm.Double | True |  |  |  |
| TaxLegalDescription | Edm.String | True | 6000 |  |  |
| TaxType | Edm.String | True |  |  | TaxType (5 values) |
| TaxYear | Edm.Int32 | True |  |  |  |
| TelephoneYNA | Edm.String | True |  |  | YesNoAvailable (3 values) |
| TerminatedDate | Edm.Date | True |  |  |  |
| TerminatedEntryTimestamp | Edm.DateTimeOffset | True |  |  |  |
| TestListing | Edm.Boolean | True |  |  |  |
| TimestampSQL | Edm.DateTimeOffset | True |  |  |  |
| TMI | Edm.String | True | 100 |  |  |
| Topography | Edm.String | True |  |  | Topography (18 values) |
| TotalExpenses | Edm.String | True | 100 |  |  |
| TotalUnfinishedArea | Edm.Double | True |  |  |  |
| TotalUnfinishedAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| Town | Edm.String | True | 100 |  |  |
| TrailerParkingSpots | Edm.Int32 | True |  |  |  |
| TransactionBrokerCompensation | Edm.String | True | 50 |  |  |
| TransactionType | Edm.String | True |  |  | TransactionType (3 values) |
| TruckLevelShippingDoors | Edm.Int32 | True |  |  |  |
| TruckLevelShippingDoorsHeightFeet | Edm.Int32 | True |  |  |  |
| TruckLevelShippingDoorsHeightInches | Edm.Int32 | True |  |  |  |
| TruckLevelShippingDoorsWidthFeet | Edm.Int32 | True |  |  |  |
| TruckLevelShippingDoorsWidthInches | Edm.Int32 | True |  |  |  |
| UFFI | Edm.String | True |  |  | UFFI (4 values) |
| UnavailableDate | Edm.Date | True |  |  |  |
| UnderContract | Edm.String | True |  |  | UnderContract (27 values) |
| UnitNumber | Edm.String | True | 25 |  |  |
| UnparsedAddress | Edm.String | True | 255 |  |  |
| Utilities | Edm.String | True |  |  | Utilities (4 values) |
| VacancyAllowance | Edm.Int32 | True |  |  |  |
| VacantLandCondoFee | Edm.Double | True |  |  |  |
| VacantLandCondoYN | Edm.Boolean | True |  |  |  |
| VendorPropertyInfoStatement | Edm.Boolean | True |  |  |  |
| View | Edm.String | True |  |  | View (29 values) |
| VirtualTourFlagYN | Edm.Boolean | True |  |  |  |
| VirtualTourURLBranded | Edm.String | True | 8000 |  |  |
| VirtualTourURLBranded2 | Edm.String | True | 255 |  |  |
| VirtualTourURLUnbranded | Edm.String | True | 8000 |  |  |
| VirtualTourURLUnbranded2 | Edm.String | True | 255 |  |  |
| Volts | Edm.Int32 | True |  |  |  |
| WashroomsType1 | Edm.Int32 | True |  |  |  |
| WashroomsType1Level | Edm.String | True |  |  | WashroomsType (10 values) |
| WashroomsType1Pcs | Edm.Int32 | True |  |  |  |
| WashroomsType2 | Edm.Int32 | True |  |  |  |
| WashroomsType2Level | Edm.String | True |  |  | WashroomsType (10 values) |
| WashroomsType2Pcs | Edm.Int32 | True |  |  |  |
| WashroomsType3 | Edm.Int32 | True |  |  |  |
| WashroomsType3Level | Edm.String | True |  |  | WashroomsType (10 values) |
| WashroomsType3Pcs | Edm.Int32 | True |  |  |  |
| WashroomsType4 | Edm.Int32 | True |  |  |  |
| WashroomsType4Level | Edm.String | True |  |  | WashroomsType (10 values) |
| WashroomsType4Pcs | Edm.Int32 | True |  |  |  |
| WashroomsType5 | Edm.Int32 | True |  |  |  |
| WashroomsType5Level | Edm.String | True |  |  | WashroomsType (10 values) |
| WashroomsType5Pcs | Edm.Int32 | True |  |  |  |
| Water | Edm.String | True |  |  | Water (6 values) |
| WaterBodyName | Edm.String | True | 50 |  |  |
| WaterBodyType | Edm.String | True |  |  | WaterBodyType (35 values) |
| WaterDeliveryFeature | Edm.String | True |  |  | WaterDeliveryFeature (4 values) |
| WaterExpense | Edm.Double | True |  |  |  |
| Waterfront | Edm.String | True |  |  | Waterfront (5 values) |
| WaterfrontAccessory | Edm.String | True |  |  | WaterfrontAccessory (18 values) |
| WaterFrontage | Edm.Double | True |  |  |  |
| WaterFrontageFt | Edm.String | True | 100 |  |  |
| WaterFrontageUnits | Edm.String | True |  |  | LinearUnits (2 values) |
| WaterfrontFeatures | Edm.String | True |  |  | WaterfrontFeatures (32 values) |
| WaterfrontYN | Edm.Boolean | True |  |  |  |
| WaterMeterYN | Edm.Boolean | True |  |  |  |
| WaterSource | Edm.String | True |  |  | WaterSource (16 values) |
| WaterView | Edm.String | True |  |  | WaterView (5 values) |
| WaterYNA | Edm.String | True |  |  | YesNoAvailable (3 values) |
| WellCapacity | Edm.Double | True |  |  |  |
| WellCapacityUnits | Edm.String | True |  |  | CapacityUnits (2 values) |
| WellDepth | Edm.Double | True |  |  |  |
| WellDepthUnits | Edm.String | True |  |  | LinearUnits (2 values) |
| Winterized | Edm.String | True |  |  | Winterized (3 values) |
| Year1LeasePrice | Edm.String | True | 100 |  |  |
| Year1LeasePriceHold | Edm.String | True | 100 |  |  |
| Year2LeasePrice | Edm.String | True | 100 |  |  |
| Year2LeasePriceHold | Edm.String | True | 100 |  |  |
| Year3LeasePrice | Edm.String | True | 100 |  |  |
| Year3LeasePriceHold | Edm.String | True | 100 |  |  |
| Year4LeasePrice | Edm.String | True | 100 |  |  |
| Year4LeasePriceHold | Edm.String | True | 100 |  |  |
| Year5LeasePrice | Edm.String | True | 100 |  |  |
| Year5LeasePriceHold | Edm.String | True | 100 |  |  |
| YearBuilt | Edm.Int32 | True |  |  |  |
| YearBuiltSource | Edm.String | True |  |  | YearBuiltSource (9 values) |
| YearExpenses | Edm.Int32 | True |  |  |  |
| Zoning | Edm.String | True | 100 |  |  |
| ZoningDesignation | Edm.String | True | 100 |  |  |
| Rooms | us.ampre.webapi.PropertyRooms | True |  |  |  |
| Media | us.ampre.webapi.Media | True |  |  |  |
| OpenHouses | us.ampre.webapi.OpenHouse | True |  |  |  |

## PropertyLandmark

- Keys: `['LandmarkKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| ClosestLatitude | Edm.Double | True |  |  |  |
| ClosestLongitude | Edm.Double | True |  |  |  |
| Distance | Edm.Double | True |  |  |  |
| DistanceUnits | Edm.String | True |  |  | LinearUnits (2 values) |
| LandmarkKey | Edm.String | True | 255 | Y |  |
| LandmarkName | Edm.String | True | 100 |  |  |
| LandmarkType | Edm.String | True |  |  | LandmarkType (1 values) |
| ListingId | Edm.String | True | 255 |  |  |
| ListingKey | Edm.String | True | 255 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |

## PropertyRooms

- Keys: `['RoomKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| ListingID | Edm.String | True | 255 |  |  |
| ListingKey | Edm.String | True | 255 |  |  |
| ListingMUI | Edm.String | True | 100 |  |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| Order | Edm.Int32 | True |  |  |  |
| RoomArea | Edm.Double | True |  |  |  |
| RoomAreaSource | Edm.String | True |  |  | AreaSource (9 values) |
| RoomAreaUnits | Edm.String | True |  |  | AreaUnits (6 values) |
| RoomDescription | Edm.String | True | 1024 |  |  |
| RoomDimensions | Edm.String | True | 50 |  |  |
| RoomFeature1 | Edm.String | True |  |  | InteriorOrRoomFeatures (291 values) |
| RoomFeature2 | Edm.String | True |  |  | InteriorOrRoomFeatures (291 values) |
| RoomFeature3 | Edm.String | True |  |  | InteriorOrRoomFeatures (291 values) |
| RoomFeatures | Edm.String | True |  |  | InteriorOrRoomFeatures (291 values) |
| RoomHeight | Edm.Double | True |  |  |  |
| RoomHeightCm | Edm.Int32 | True |  |  |  |
| RoomHeightIn | Edm.Int32 | True |  |  |  |
| RoomKey | Edm.String | True | 255 | Y |  |
| RoomLength | Edm.Double | True |  |  |  |
| RoomLengthCm | Edm.Int32 | True |  |  |  |
| RoomLengthIn | Edm.Int32 | True |  |  |  |
| RoomLengthWidthSource | Edm.String | True |  |  | RoomLengthWidthSource (values not fetched) |
| RoomLengthWidthUnits | Edm.String | True |  |  | LinearUnits (2 values) |
| RoomLevel | Edm.String | True |  |  | RoomLevel (11 values) |
| RoomStatus | Edm.String | True |  |  | RoomStatus (2 values) |
| RoomType | Edm.String | True |  |  | RoomType (40 values) |
| RoomWidth | Edm.Double | True |  |  |  |
| RoomWidthCm | Edm.Int32 | True |  |  |  |
| RoomWidthIn | Edm.Int32 | True |  |  |  |
| Property | us.ampre.webapi.Property | True |  |  |  |

## Queue

- Keys: `['QueueTransactionKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| ClassName | Edm.String | True |  |  | PropertyType (3 values) |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |
| OriginatingSystemID | Edm.String | True | 25 |  |  |
| OriginatingSystemName | Edm.String | True | 255 |  |  |
| OriginatingSystemQueueKey | Edm.String | True | 255 |  |  |
| QueueTransactionKey | Edm.String | True | 255 | Y |  |
| QueueTransactionType | Edm.String | True |  |  | QueueTransactionType (6 values) |
| ResourceName | Edm.String | True |  |  | ResourceName (9 values) |
| ResourceRecordKey | Edm.String | True | 255 |  |  |
| SourceSystemID | Edm.String | True | 25 |  |  |
| SourceSystemName | Edm.String | True | 255 |  |  |
| SourceSystemQueueKey | Edm.String | True | 255 |  |  |

## RelatedLookup

- Keys: `['RelatedLookupKey']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| LookupKey | Edm.String | True | 100 |  |  |
| RelatedLookupKey | Edm.String | True | 100 | Y |  |
| ModificationTimestamp | Edm.DateTimeOffset | True |  |  |  |

## VisualAttribute

- Keys: `['Id']`

| Field | Type | Nullable | MaxLength | Key | Lookup |
|---|---|---:|---:|:---:|---|
| CreateDate | Edm.DateTimeOffset | True |  |  |  |
| Id | Edm.Int32 | True |  | Y |  |
| ListingKey | Edm.String | True | 100 |  |  |
| MediaKey | Edm.String | True | 100 |  |  |
| ModifyDate | Edm.DateTimeOffset | True |  |  |  |
| ProcessedJson | Edm.String | True | 16000 |  |  |
| RoomKey | Edm.String | True | 100 |  |  |
| VisualJson | Edm.String | True | 16000 |  |  |
