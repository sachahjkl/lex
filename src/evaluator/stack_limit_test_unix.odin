#+build linux, darwin, freebsd, openbsd, netbsd
package evaluator

import "core:sys/posix"
import "core:testing"

// The runner creates each thread with the stack limit of the process.
@(test)
the_thread_of_a_test_holds_the_stack_bound :: proc(t: ^testing.T) {
	limit: posix.rlimit
	testing.expect(t, posix.getrlimit(.STACK, &limit) == .OK)
	testing.expectf(t, limit.rlim_cur == posix.RLIM_INFINITY || u64(limit.rlim_cur) >= 2 * TEST_STACK_BYTES, "the stack limit %d holds less than twice %d bytes", limit.rlim_cur, TEST_STACK_BYTES)
}
