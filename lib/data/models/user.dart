// lib/data/models/user.dart

/// 대표적인 앱 사용자 모델.
/// - id          : 유저를 구분하는 고유 ID (예: Firebase UID, 로컬 UUID 등)
/// - displayName : 화면에 표시할 이름
/// - email       : 로그인 이메일 (없을 수도 있음)
/// - photoUrl    : 프로필 이미지 URL (없을 수도 있음)
/// - parrots     : 유저가 보유한 패롯 수 (기본값 0)
/// - unreadNotificationCount: 읽지 않은 알림 수
/// - blockedUserIds: 차단한 유저 ID 목록
/// - createdAt   : 계정이 처음 생성된 시각 (없으면 null)
/// - updatedAt   : 마지막으로 정보가 갱신된 시각 (없으면 null)
/// 로그인하지 않은 사람의 계정 id(정리 잡 반복 125).
///
/// 로그인 전에도 낱말·문장·연습 기록을 쓸 수 있어야 하므로, 화면은
/// `currentUser?.id ?? guestAccountId`로 **이 이름을 써서** 기기에 저장한다.
/// 저장소 키에 그대로 들어가므로(`parrokit.my_words.v1.guest`) **바꾸면 그
/// 기기에 쌓인 것을 못 찾는다.**
/// 사람 문서의 **안 읽은 알림 수** 칸(정리 잡 반복 142).
///
/// 뱃지에 뜨는 숫자다. 이 칸 하나를 **셋이 쓰고 둘이 읽는다.**
/// - 서버가 알림을 만들 때 +1
///   (`functions/src/communityNotifications.ts`)
/// - 알림 저장소가 읽음·지움에서 -1, 모두 읽음에서 0
///   (`community_notification_repository_impl.dart`)
/// - 사람 저장소가 **다시 세어 덮어쓴다**
///   (`firebase_user_service.syncUnreadNotificationCount`)
/// - 읽는 쪽은 `AppUser.fromJson`과 패롯 환산 마이그레이션
///
/// 어긋나면 **조용하다.** 쓰는 쪽과 읽는 쪽이 다른 이름을 보면 뱃지가 늘 0이라
/// **안 읽은 알림이 있는 줄 모른다**(알림 목록에는 떠 있다). 거꾸로 읽는 쪽만
/// 어긋나도 같은 꼴이다.
///
/// 기기에 두는 키(`user.unreadNotificationCount`)는 **다른 자리**다
/// (`user_prefs.dart`). 그것은 서버 칸 이름과 묶이지 않는다 — 바꾸면 그 기기에
/// 쌓인 것을 못 찾는다.
const String unreadNotificationCountField = 'unreadNotificationCount';

/// 사람 문서의 **닉네임** 칸(정리 잡 반복 162).
///
/// **서버가 계정을 지울 때 이 칸을 읽어 그 닉네임을 풀어 준다**
/// (`functions/src/accountDelete.ts`: `snap.get("displayName")`). 앱이 다른
/// 이름으로 쓰면 탈퇴해도 닉네임이 안 풀려 **아무도 못 쓰는 닉네임**이 남는다.
/// 닉네임으로 사람을 찾는 조회와 댓글에 지금 닉네임을 붙이는 자리도 이 칸을
/// 본다.
const String displayNameField = 'displayName';

/// 남에게 보이는 프로필 컬렉션. `profiles/{uid}`(2026-12-15).
///
/// `users/{uid}`는 email·fcmTokens가 있어 **주인만 읽는다**(firestore.rules).
/// 글쓴이 이름·사진처럼 남의 것을 보여 줄 때는 여기를 읽는다. 앱은 쓰지
/// 못하고, 서버 함수 `mirrorPublicProfile`이 사람 문서의 [displayNameField]와
/// `photoUrl`을 같은 이름으로 옮겨 둔다. 사람 문서가 지워지면 같이 지워진다.
const String publicProfilesCollection = 'profiles';

const String guestAccountId = 'guest';

/// 이 계정의 것을 **서버에 둘지**. 아니면 이 기기에만 둔다.
///
/// 전에는 이 판단이 `my_sentence_store`·`my_word_store`에 따로 적혀 있었다.
/// 한 곳만 `guest` 검사를 빠뜨리면 **로그인 안 한 사람의 것을 서버에 쓰려
/// 하거나**, 반대로 로그인한 사람의 것을 기기에만 남긴다.
///
/// 빈 글도 서버에 두지 않는다. 지금 동작 그대로 **`trim()`은 하지 않는다** —
/// 공백만 있는 계정 id는 실제로 오지 않고(Firebase uid), 다듬기 시작하면
/// 판단이 달라지는 자리가 생긴다(`share_my_sentence_sheet`는 다듬는다).
bool isCloudAccountId(String accountId) =>
    accountId.isNotEmpty && accountId != guestAccountId;

class AppUser {
  final String id;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final int parrots;
  final int crackers;

  /// 구독으로 매달 받는 패롯. 보통 패롯과 따로 센다(5차).
  ///
  /// 쓸 때는 서버가 이쪽부터 깎고, 기간이 끝나면 사라진다. 환전은 안 된다.
  final int subParrots;
  final int unreadNotificationCount;
  final List<String> blockedUserIds;

  /// 지금 쓸 수 있는 패롯. 구독으로 받은 것까지 더한 값이다.
  int get spendableParrots => parrots + subParrots;

  /// 하위 호환성 (기존 코인 시스템과 패롯을 동일 취급).
  /// 쓸 수 있는지 보는 자리에서 쓰므로 구독 패롯까지 센다.
  int get coins => spendableParrots;

  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastNicknameChangedAt;

  const AppUser({
    required this.id,
    this.displayName,
    this.email,
    this.photoUrl,
    this.parrots = 20,
    this.crackers = 1000,
    this.subParrots = 0,
    this.unreadNotificationCount = 0,
    this.blockedUserIds = const [],
    this.createdAt,
    this.updatedAt,
    this.lastNicknameChangedAt,
  });

  /// 재화 증감이 적용된 새 인스턴스를 반환합니다.
  AppUser addParrots(int delta) {
    return copyWith(parrots: parrots + delta);
  }

  AppUser addCrackers(int delta) {
    return copyWith(crackers: crackers + delta);
  }

  // 기존 호환용 메서드
  AppUser addCoins(int delta) => addParrots(delta);

  /// 일부 필드만 변경해서 새 인스턴스를 만들기 위한 헬퍼입니다.
  AppUser copyWith({
    String? id,
    String? displayName,
    bool clearDisplayName = false,
    String? email,
    String? photoUrl,
    bool clearPhotoUrl = false,
    int? parrots,
    int? crackers,
    int? subParrots,
    int? unreadNotificationCount,
    List<String>? blockedUserIds,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? lastNicknameChangedAt,
  }) {
    return AppUser(
      id: id ?? this.id,
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      email: email ?? this.email,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      parrots: parrots ?? this.parrots,
      crackers: crackers ?? this.crackers,
      subParrots: subParrots ?? this.subParrots,
      unreadNotificationCount:
          unreadNotificationCount ?? this.unreadNotificationCount,
      blockedUserIds: blockedUserIds ?? this.blockedUserIds,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      lastNicknameChangedAt:
          lastNicknameChangedAt ?? this.lastNicknameChangedAt,
    );
  }

  /// JSON → AppUser
  /// Firestore, REST API 등에서 내려오는 JSON을 그대로 매핑할 때 사용합니다.
  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String,
      displayName: json[displayNameField] as String?,
      email: json['email'] as String?,
      photoUrl: json['photoUrl'] as String?,
      parrots: (json['parrots'] as num?)?.toInt() ??
          (json['coins'] as num?)?.toInt() ??
          0,
      crackers: (json['crackers'] as num?)?.toInt() ?? 0,
      subParrots: (json['subParrots'] as num?)?.toInt() ?? 0,
      unreadNotificationCount:
          (json[unreadNotificationCountField] as num?)?.toInt() ?? 0,
      blockedUserIds: (json['blockedUserIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((id) => id.isNotEmpty)
              .toList() ??
          const [],
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
      lastNicknameChangedAt: _parseDateTime(json['lastNicknameChangedAt']),
    );
  }

  /// AppUser → JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      displayNameField: displayName,
      'email': email,
      'photoUrl': photoUrl,
      'parrots': parrots,
      'crackers': crackers,
      'subParrots': subParrots,
      unreadNotificationCountField: unreadNotificationCount,
      'blockedUserIds': blockedUserIds,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'lastNicknameChangedAt': lastNicknameChangedAt?.toIso8601String(),
    };
  }

  /// createdAt/updatedAt 등에 들어올 수 있는 값을 DateTime으로 변환하는 유틸.
  /// - DateTime
  /// - String (ISO8601)
  /// - Timestamp(ms) 형태 num
  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      return DateTime.tryParse(value);
    }
    if (value is num) {
      // ms 기준 타임스탬프라고 가정
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    return null;
  }

  @override
  String toString() {
    return 'AppUser(id: $id, displayName: $displayName, email: $email, photoUrl: $photoUrl, parrots: $parrots, crackers: $crackers, unreadNotificationCount: $unreadNotificationCount, blockedUserIds: $blockedUserIds)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUser &&
        other.id == id &&
        other.displayName == displayName &&
        other.email == email &&
        other.photoUrl == photoUrl &&
        other.parrots == parrots &&
        other.crackers == crackers &&
        other.unreadNotificationCount == unreadNotificationCount &&
        _sameBlockedUsers(other.blockedUserIds, blockedUserIds) &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode {
    return Object.hash(
      id,
      displayName,
      email,
      photoUrl,
      parrots,
      crackers,
      unreadNotificationCount,
      Object.hashAll(blockedUserIds),
      createdAt,
      updatedAt,
    );
  }

  static bool _sameBlockedUsers(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) return false;
    }
    return true;
  }
}
