#!/bin/bash
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh" || exit 1

# The archxfce theme must leave the host alone with --dry-run and --prefix.
theme=$REPO_ROOT/Themes/archxfce/theme.sh
calls=$TEST_ROOT/calls
tree=$TEST_ROOT/tree
mkdir bin || fail "Cannot create fixture"
for program in groupadd usermod systemctl; do
    printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$program" "$calls" > "bin/$program"
done
chmod +x bin/* || fail "Cannot create stubs"
export PATH=$TEST_ROOT/bin:$PATH LIVE_USER=demo
mkdir -p "$tree"/etc/default "$tree"/etc/systemd/system "$tree"/home/demo || fail "Cannot create tree"
: > "$calls"

find "$tree" | sort > before
for options in "--dry-run --prefix=$tree" "--dry-run"; do
    # shellcheck disable=SC2086
    "$theme" $options < /dev/null > log 2>&1 || { cat log; fail "Failed with $options"; }
    [[ ! -s $calls ]] || { cat "$calls"; fail "Commands run with $options"; }
done
find "$tree" | sort | cmp - before || fail "A dry run changed the tree"
grep -q 'usermod -a -G autologin demo' log || fail "The dry run does not tell what it would do"

"$theme" --prefix="$tree" < /dev/null > log 2>&1 || { cat log; fail "Failed with --prefix"; }
assert_eq "systemctl --root=$tree enable lightdm systemd-resolved" "$(cat "$calls")" \
    "Only the units of the tree may change"
grep -q 'not added to the group' log || fail "The skipped group is not reported"
xml=.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml
[[ -s $tree/etc/lightdm/lightdm.conf && -s $tree/etc/skel/$xml ]] || fail "Files missing in the tree"
cmp "$tree/etc/skel/$xml" "$tree/home/demo/$xml" || fail "The live user lacks the settings"
