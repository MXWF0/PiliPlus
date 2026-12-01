class RoomInfo {
  int? uid;
  String? title;
  String? cover;
  String? appBackground;
  int? areaId;
  String? areaName;
  int? parentAreaId;

  RoomInfo({
    this.uid,
    this.title,
    this.cover,
    this.appBackground,
    this.areaId,
    this.areaName,
    this.parentAreaId,
  });

  factory RoomInfo.fromJson(Map<String, dynamic> json) => RoomInfo(
    uid: json['uid'] as int?,
    title: json['title'] as String?,
    cover: json['cover'] as String?,
    appBackground: json['app_background'] as String?,
    areaId: json['area_id'] as int?,
    areaName: json['area_name'] as String?,
    parentAreaId: json['parent_area_id'] as int?,
  );
}
