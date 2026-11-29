#!/bin/zsh
# رفع رقم النسخة في الآيفون والأندرويد معاً (قرار المالك ٢٠٢٦-١١-٢٩: الرقمان متطابقان دائماً)
#
# الاستعمال:
#   scripts/bump-version.sh 1.0.3          ← الإصدار 1.0.3 ورقم البناء = الحالي + 1
#   scripts/bump-version.sh 1.0.3 60       ← الإصدار 1.0.3 ورقم البناء 60
#
# يغيّر ثلاثة أماكن:
#   ١) الآيفون: MARKETING_VERSION و CURRENT_PROJECT_VERSION في FamilyTreeV2.xcodeproj/project.pbxproj
#   ٢) الأندرويد: version في pubspec.yaml
#   ٣) الأندرويد: kAppBuild و kAppVersionName في lib/core/data/admin_settings.dart
# ولا يحفظ (commit) شيئاً — راجع التغيير ثم احفظه في كل مستودع.

set -euo pipefail

IOS_ROOT="${IOS_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
ANDROID_ROOT="${ANDROID_ROOT:-/Users/hasan/Developer/FamilyTreeV2-Flutter}"
PBX="$IOS_ROOT/FamilyTreeV2.xcodeproj/project.pbxproj"
PUBSPEC="$ANDROID_ROOT/pubspec.yaml"
SETTINGS="$ANDROID_ROOT/lib/core/data/admin_settings.dart"

die() { print -u2 "خطأ: $1"; exit 1; }

[[ $# -ge 1 ]] || die "اكتب الإصدار، مثل: scripts/bump-version.sh 1.0.3"
NEW_VERSION="$1"
[[ "$NEW_VERSION" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || die "الإصدار بصيغة 1.0.3"
for f in "$PBX" "$PUBSPEC" "$SETTINGS"; do [[ -f "$f" ]] || die "الملف غير موجود: $f"; done

# الأرقام الحالية
IOS_BUILDS=(${(u)$(grep -o 'CURRENT_PROJECT_VERSION = [0-9]*;' "$PBX" | grep -o '[0-9]*')})
IOS_VERSIONS=(${(u)$(grep -o 'MARKETING_VERSION = [0-9.]*;' "$PBX" | sed 's/MARKETING_VERSION = //; s/;//')})
[[ ${#IOS_BUILDS} -eq 1 ]] || die "أرقام البناء في الآيفون غير موحّدة: ${IOS_BUILDS[*]}"
[[ ${#IOS_VERSIONS} -eq 1 ]] || die "الإصدارات في الآيفون غير موحّدة: ${IOS_VERSIONS[*]}"
IOS_BUILD=${IOS_BUILDS[1]}; IOS_VERSION=${IOS_VERSIONS[1]}

PUB_LINE=$(grep -E '^version: ' "$PUBSPEC")
AND_VERSION=${${PUB_LINE#version: }%%+*}
AND_BUILD=${PUB_LINE##*+}
K_BUILD=$(grep -oE 'const int kAppBuild = [0-9]+;' "$SETTINGS" | grep -oE '[0-9]+')
[[ "$AND_BUILD" == "$K_BUILD" ]] || die "الأندرويد غير متطابق داخلياً: pubspec $AND_BUILD و kAppBuild $K_BUILD"

CURRENT_MAX=$(( IOS_BUILD > AND_BUILD ? IOS_BUILD : AND_BUILD ))
NEW_BUILD="${2:-$(( CURRENT_MAX + 1 ))}"
[[ "$NEW_BUILD" =~ '^[0-9]+$' ]] || die "رقم البناء رقم صحيح"
(( NEW_BUILD > CURRENT_MAX )) || die "رقم البناء $NEW_BUILD لازم يكون أكبر من $CURRENT_MAX"

print "الآيفون:   $IOS_VERSION ($IOS_BUILD)  →  $NEW_VERSION ($NEW_BUILD)"
print "الأندرويد: $AND_VERSION ($AND_BUILD)  →  $NEW_VERSION ($NEW_BUILD)"

sed -i '' "s/CURRENT_PROJECT_VERSION = [0-9]*;/CURRENT_PROJECT_VERSION = $NEW_BUILD;/; s/MARKETING_VERSION = [0-9.]*;/MARKETING_VERSION = $NEW_VERSION;/" "$PBX"
sed -i '' -E "s/^version: .*/version: $NEW_VERSION+$NEW_BUILD/" "$PUBSPEC"
sed -i '' -E "s/const int kAppBuild = [0-9]+;/const int kAppBuild = $NEW_BUILD;/" "$SETTINGS"
sed -i '' -E "s/kAppVersionName = '[0-9.]+'/kAppVersionName = '$NEW_VERSION'/" "$SETTINGS"

# تحقّق بعد التغيير
grep -q "CURRENT_PROJECT_VERSION = $NEW_BUILD;" "$PBX" || die "لم يتغيّر رقم البناء في الآيفون"
grep -q "^version: $NEW_VERSION+$NEW_BUILD$" "$PUBSPEC" || die "لم يتغيّر pubspec"
grep -q "const int kAppBuild = $NEW_BUILD;" "$SETTINGS" || die "لم يتغيّر kAppBuild"
print "تم. راجع التغيير ثم احفظه في المستودعين."
