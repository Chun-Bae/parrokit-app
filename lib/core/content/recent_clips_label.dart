/// 최근에 본 클립 줄에 쓰는 이름(5차). 누르면 보던 자리에서 이어진다
/// (`ClipPlaces`).
const recentClipsTitle = '최근 본 클립';

/// 그 줄에 담는 개수. 클립이 이보다 많을 때만 줄을 그린다. 적으면 바로 아래
/// '모든 클립'에 같은 클립이 다 나와서 같은 목록을 두 번 보게 된다(12-29).
const recentClipsMax = 6;

/// 최근 본 클립 줄을 그릴지. [recents]는 본 것, [clips]는 보관함 전체 개수다.
bool showsRecentClips({required int recents, required int clips}) =>
    recents > 0 && clips > recentClipsMax;
