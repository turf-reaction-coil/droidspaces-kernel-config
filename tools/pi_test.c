/* Exercises priority inheritance futexes, the code that 002-cve-2026-43499 changes. */
#define _GNU_SOURCE
#include <errno.h>
#include <linux/futex.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

static pthread_mutex_t m;
static long counter;
static atomic_int f1, f2, ready;

static long fut(atomic_int *u, int op, long val, void *t, atomic_int *u2, int v3)
{
	return syscall(SYS_futex, u, op | FUTEX_PRIVATE_FLAG, val, t, u2, v3) < 0 ? -errno : 0;
}
static void *hammer(void *a)
{
	for (int i = 0; i < 20000; i++) { pthread_mutex_lock(&m); counter++; pthread_mutex_unlock(&m); }
	return a;
}
static long wait_requeue(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t); t.tv_sec += 2;
	return fut(&f1, FUTEX_WAIT_REQUEUE_PI, 0, &t, &f2, 0);
}
static void *first(void *a)
{
	ready++;
	long r = wait_requeue();
	if (!r) fut(&f2, FUTEX_UNLOCK_PI, 0, 0, 0, 0);
	return (void *)r;
}
static void *owner(void *a)
{
	fut(&f2, FUTEX_LOCK_PI, 0, 0, 0, 0);
	ready++;
	long r = wait_requeue();
	fut(&f2, FUTEX_UNLOCK_PI, 0, 0, 0, 0);
	return (void *)r;
}
int main(void)
{
	pthread_t t[8], a, b;
	pthread_mutexattr_t at;
	void *ra, *rb;
	int bad = 0;

	pthread_mutexattr_init(&at);
	pthread_mutexattr_setprotocol(&at, PTHREAD_PRIO_INHERIT);
	pthread_mutex_init(&m, &at);
	for (int i = 0; i < 8; i++) pthread_create(&t[i], 0, hammer, 0);
	for (int i = 0; i < 8; i++) pthread_join(t[i], 0);
	printf("%s pi_mutex\n", counter == 160000 ? "OK" : "FAIL");

	/* The second requeued waiter owns the target lock: must fail cleanly with EDEADLK. */
	for (int i = 0; i < 3; i++) {
		f1 = f2 = ready = 0;
		pthread_create(&a, 0, first, 0);
		while (ready < 1) usleep(1000);
		usleep(100000);
		pthread_create(&b, 0, owner, 0);
		while (ready < 2) usleep(1000);
		usleep(100000);
		long r = fut(&f1, FUTEX_CMP_REQUEUE_PI, 1, (void *)8L, &f2, 0);
		pthread_join(a, &ra); pthread_join(b, &rb);
		printf("requeue %ld, first %ld, owner %ld\n", r, (long)ra, (long)rb);
		if (r != -EDEADLK) bad = 1;
	}
	printf("%s pi_requeue_deadlock\n", bad ? "FAIL" : "OK");
	return 0;
}
