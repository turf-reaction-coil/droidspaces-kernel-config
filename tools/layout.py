"""Print size and member offsets of every struct in a vmlinux, from pahole."""
import re, subprocess, sys
WANT = """rq cfs_rq rt_rq dl_rq task_group task_struct signal_struct sched_entity css_set cgroup
cgroup_root cgroup_subsys cgroup_subsys_state mem_cgroup blkcg cpuset user_struct css_task_iter""".split()
print("== sizes")
sizes = subprocess.run(["pahole", "--sizes", sys.argv[1]], capture_output=True, text=True, check=True).stdout
print("\n".join(sorted(set(sizes.splitlines()))))
for name in WANT:
    text = subprocess.run(["pahole", "-C", name, sys.argv[1]], capture_output=True, text=True).stdout
    print("==", name)
    for line in text.splitlines():
        m = re.match(r"\s+(.*?);\s*/\*\s+(\d+)(?::\s*\d+)?\s+(\d+)\s*\*/", line)
        if m:
            print(m[2], m[3], re.sub(r"\s+", " ", m[1]))
