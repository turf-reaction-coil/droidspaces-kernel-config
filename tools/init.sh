#!/bin/busybox sh
# Runs as PID 1 inside QEMU. Every check prints OK or FAIL.
/bin/busybox --install -s /bin
export PATH=/bin
mkdir -p /proc /sys /dev /cg /v1p /v1c
mount -t proc p /proc; mount -t sysfs s /sys; mount -t devtmpfs d /dev
[ -c /dev/null ] || { echo "FAIL no /dev/null"; poweroff -f; }
ok() { echo "OK $1"; }
bad() { echo "FAIL $1"; }
check() { n=$1; shift; if "$@"; then ok "$n"; else bad "$n"; fi; }
cat /proc/cgroups
[ -e /proc/sys/kernel/sched_cfs_bandwidth_slice_us ] && ok cfs_sysctl || bad cfs_sysctl
mount -t cgroup2 c /cg
grep -q pids /cg/cgroup.controllers && ok pids_controller || bad pids_controller
grep -q cpu /cg/cgroup.controllers && ok cpu_controller || bad cpu_controller
echo "+pids +cpu +memory +io" > /cg/cgroup.subtree_control || bad subtree_control
[ -x /pi_test ] && { /pi_test || bad pi_test; }
# process limit
mkdir /cg/p; echo 10 > /cg/p/pids.max
sh -c 'echo $$ > /cg/p/cgroup.procs; i=0; while [ $i -lt 30 ]; do sleep 4 & i=$((i+1)); done; sleep 1' 2>/dev/null &
sleep 2
cur=$(cat /cg/p/pids.current); echo "pids.current $cur"; cat /cg/p/pids.events
[ "$cur" -gt 5 ] && [ "$cur" -le 10 ] && ok pids_limit || bad pids_limit
grep -q "max [1-9]" /cg/p/pids.events && ok pids_event || bad pids_event
wait; sleep 4; echo 1 > /cg/p/cgroup.freeze; echo 0 > /cg/p/cgroup.freeze
# the shell that is PID 1 only reaps orphans in wait, and zombies stay charged
sleep 0.1 & wait
left=$(cat /cg/p/pids.current); echo "left $left, zombies $(grep -l '^State:.*Z' /proc/[0-9]*/status 2>/dev/null | wc -l)"
[ "$left" = 0 ] && ok pids_uncharge || bad pids_uncharge
check pids_rmdir rmdir /cg/p
# CPU limit, on nested groups
mkdir /cg/c; echo "+cpu +pids" > /cg/c/cgroup.subtree_control; mkdir /cg/c/d
echo "20000 100000" > /cg/c/cpu.max
sh -c 'echo $$ > /cg/c/d/cgroup.procs; while :; do :; done' & a=$!
sh -c 'echo $$ > /cg/c/d/cgroup.procs; while :; do :; done' & b=$!
sleep 1; u0=$(sed -n 's/usage_usec //p' /cg/c/cpu.stat); t0=$(cut -d' ' -f1 /proc/uptime | tr -d .)
sleep 8; u1=$(sed -n 's/usage_usec //p' /cg/c/cpu.stat); t1=$(cut -d' ' -f1 /proc/uptime | tr -d .)
pct=$(( (u1-u0) / ((t1-t0)*100) )); echo "cpu $pct percent"; cat /cg/c/cpu.stat
[ "$pct" -ge 10 ] && [ "$pct" -le 30 ] && ok cpu_limit || bad cpu_limit
# hotplug while throttled
i=0; while [ $i -lt 5 ]; do echo 0 > /sys/devices/system/cpu/cpu1/online; sleep 0.3; echo 1 > /sys/devices/system/cpu/cpu1/online; i=$((i+1)); done
check hotplug grep -q "0-" /sys/devices/system/cpu/online
echo "max 100000" > /cg/c/cpu.max; sleep 1; echo "5000 50000" > /cg/c/cpu.max; sleep 1
kill $a $b; wait; sleep 1
rmdir /cg/c/d /cg/c && ok cpu_rmdir || bad cpu_rmdir
# create, fill, move and remove many groups
i=0; while [ $i -lt 120 ]; do
  mkdir -p /cg/s$i/x; echo "+pids" > /cg/s$i/cgroup.subtree_control; echo 50 > /cg/s$i/pids.max
  sleep 60 & p=$!; echo $p > /cg/s$i/x/cgroup.procs
  [ $((i%3)) = 0 ] && { echo "-pids" > /cg/cgroup.subtree_control; echo "+pids" > /cg/cgroup.subtree_control; }
  echo $p > /cg/cgroup.procs; kill $p; rmdir /cg/s$i/x /cg/s$i || bad stress_$i
  i=$((i+1)); done 2>/tmp.err; wait; ok stress
# the other added controllers, when this kernel has them
for c in devices net_cls perf_event; do
  grep -q "^$c" /proc/cgroups || continue
  mkdir -p /v1x; i=0; while [ $i -lt 5 ]; do
    mount -t cgroup -o $c none /v1x || { bad v1_$c; break; }
    mkdir /v1x/a; [ $c = devices ] && { echo "a *:* rwm" > /v1x/a/devices.deny; echo "c 1:3 rwm" > /v1x/a/devices.allow; }
    sh -c "echo \$\$ > /v1x/a/tasks; head -c1 /dev/zero >/dev/null 2>&1; echo \$? > /res; exec sleep 0.2"
    [ $c = devices ] && [ "$(cat /res)" = 0 ] && bad devices_deny
    rmdir /v1x/a; sleep 0.5; umount /v1x; sleep 0.3; i=$((i+1)); done; ok v1_$c
done
# A v1 hierarchy only goes away when its removed groups are gone, hence the sleep before umount.
# move the controllers to v1 hierarchies and back, as Android does for cpu
echo "-pids -cpu -memory -io" > /cg/cgroup.subtree_control
i=0; while [ $i -lt 10 ]; do
  mount -t cgroup -o pids none /v1p && mount -t cgroup -o cpu none /v1c || { bad v1_mount; break; }
  mkdir /v1p/a /v1c/a; echo 3 > /v1p/a/pids.max; echo 20000 > /v1c/a/cpu.cfs_quota_us
  sleep 60 & p=$!; echo $p > /v1p/a/cgroup.procs; echo $p > /v1c/a/cgroup.procs
  [ "$(cat /v1p/a/pids.current)" = 1 ] || bad v1_count
  grep -q $p /v1p/a/tasks || bad v1_tasks
  kill $p; wait; sleep 0.2; rmdir /v1p/a /v1c/a; sleep 0.5; umount /v1p /v1c; sleep 0.3; i=$((i+1)); done
n=0; until grep -q pids /cg/cgroup.controllers || [ $n -ge 10 ]; do sleep 1; n=$((n+1)); done
echo "back after $n s: $(cat /cg/cgroup.controllers)"; cat /proc/cgroups; grep cgroup /proc/mounts
grep -q pids /cg/cgroup.controllers && ok v1_rebind || bad v1_rebind
dmesg | grep -E "BUG:|WARNING:|KASAN:|Call trace:|Oops|_(add|del) corruption" | head -20 > /dm
[ -s /dm ] && { bad dmesg; cat /dm; dmesg | tail -80; } || ok dmesg
echo "TEST DONE"; poweroff -f
