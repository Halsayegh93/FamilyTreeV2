// فحص نسخة الأعضاء المحفوظة ودور المشاهد (Core/MembersCopyGuard.swift + Core/CacheManager.swift، ٢٠٢٦-١٢-٠١) — بلا محاكي:
//   xcrun swiftc -o /tmp/members-copy-role FamilyTreeV2/FamilyTreeV2/Core/CacheManager.swift \
//     FamilyTreeV2/FamilyTreeV2/Core/MembersCopyGuard.swift tests/members-copy-role/main.swift && /tmp/members-copy-role
import Foundation

var failures = 0
func check<T: Equatable>(_ got: T, _ want: T, _ label: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label): got \(got) want \(want)"); failures += 1 }
}

// MARK: قرار العرض
var g = MembersCopyGuard()
check(g.savedCopyLoaded(role: nil), .discard, "copy without a role (old format) → deleted, never shown")
check(g.savedCopyLoaded(role: "  "), .discard, "blank role → deleted")
check(g.savedCopyLoaded(role: "admin"), .show, "role not known yet → shown (last thing the server said)")
check(g.fromSavedCopy, true, "list is the saved copy")
check(g.saveRole, "admin", "re-saved with its own role")

// الدور عُرف بعد العرض: خُفّض المدير إلى عضو
check(g.roleConfirmed("member"), .dropSavedCopy, "demoted after the copy was shown → drop from memory and disk")
check(g.fromSavedCopy, false, "copy gone")
check(g.saveRole, nil, "nothing to save until the server list arrives")
check(g.savedCopyLoaded(role: "admin"), .discard, "same copy read again under the known role → deleted")
g.serverListArrived(viewerRole: "member")
check(g.saveRole, "member", "server list saved under the new role")
check(g.roleConfirmed("member"), .none, "same role → nothing")

// الدور مطابق
var same = MembersCopyGuard()
_ = same.savedCopyLoaded(role: "owner")
check(same.roleConfirmed("owner"), .none, "matching role → copy kept")
check(same.roleConfirmed("OWNER"), .none, "role compare ignores case")

// قائمة الخادم بالدور السابق ثم تغيّر الدور (تحديث حيّ)
var live = MembersCopyGuard()
live.serverListArrived(viewerRole: "admin")
check(live.roleConfirmed("monitor"), .refetch, "role changed under a server list → delete disk copy and refetch")
check(live.saveRole, nil, "old-role list is never saved")
live.serverListArrived(viewerRole: "monitor")
check(live.saveRole, "monitor", "new list saved under the new role")

// بلا صفّ للمشاهد في الرد: آخر دور أكّده الخادم
var noRow = MembersCopyGuard()
check(noRow.roleConfirmed("member"), .none, "role known before any list")
noRow.serverListArrived(viewerRole: nil)
check(noRow.saveRole, "member", "falls back to the confirmed role")
var unknown = MembersCopyGuard()
unknown.serverListArrived(viewerRole: nil)
check(unknown.saveRole, nil, "role unknown → not saved")

// MARK: إعادة الجلب بعد عرض النسخة
var r = MembersCopyGuard()
check(r.retriesAfterFailure, false, "no copy shown → no automatic retry")
_ = r.savedCopyLoaded(role: "member")
check(r.retriesAfterFailure, true, "copy shown → failures retry")
check([r.nextRetryDelay(), r.nextRetryDelay(), r.nextRetryDelay(), r.nextRetryDelay(), r.nextRetryDelay(), r.nextRetryDelay()],
      [5, 15, 60, 300, 300, 300], "5 s, 15 s, 60 s, then every 5 min")
r.serverListArrived(viewerRole: "member")
check(r.retriesAfterFailure, false, "server list arrived → retries stop")
check(r.retryAttempt, 0, "attempts reset")

// MARK: القرص: الدور يُحفظ مع النسخة، والحذف
let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: dir) }
let cache = CacheManager(directory: dir)
cache.beginAccount(UUID())
let session = cache.session
cache.save(["row-1"], for: .members, in: session, viewerRole: "admin")
Thread.sleep(forTimeInterval: 1.9)
let sem = DispatchSemaphore(value: 0)
var tagged: (value: [String], info: CacheManager.SavedInfo?)?
var savedAt: Date?
Task {
    tagged = await cache.loadTaggedAsync([String].self, for: .members, in: session)
    savedAt = await cache.savedAtAsync(for: .members, in: session)
    sem.signal()
}
sem.wait()
check(tagged?.value ?? [], ["row-1"], "copy reads back")
check(tagged?.info?.viewerRole, "admin", "viewer role stored with the copy")
check(savedAt.map { abs($0.timeIntervalSinceNow) < 10 } ?? false, true, "saved time recorded («آخر تحديث»)")
cache.save(["legacy"], for: .news, in: session)
Thread.sleep(forTimeInterval: 0.6)
let sem2 = DispatchSemaphore(value: 0)
var legacy: (value: [String], info: CacheManager.SavedInfo?)?
Task { legacy = await cache.loadTaggedAsync([String].self, for: .news, in: session); sem2.signal() }
sem2.wait()
check(legacy?.info?.viewerRole == nil, true, "a copy saved without a role reads back with none")
cache.remove(.members, in: session)
check(cache.load([String].self, for: .members) == nil, true, "removed copy is gone from disk")
let sem3 = DispatchSemaphore(value: 0)
var afterRemove: Date?
Task { afterRemove = await cache.savedAtAsync(for: .members, in: session); sem3.signal() }
sem3.wait()
check(afterRemove == nil, true, "and its saved time too")

print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
