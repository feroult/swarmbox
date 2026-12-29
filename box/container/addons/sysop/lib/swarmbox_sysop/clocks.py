"""The clocks of the sysop. A box may sleep (docs/power.md): the clock of the wall goes on meanwhile, the monotonic one stands still."""
import time


def steady_clock():
    """The wall clock of now, advanced by the monotonic clock: a countdown or the time budget of a goal (epochs, compared in this process) must not be
    stretched by a wall clock that jumps back (NTP), nor end because the box slept. One goal lives for minutes, so the two clocks cannot drift apart
    enough to matter."""
    w0, m0 = time.time(), time.monotonic()
    return lambda: w0 + (time.monotonic() - m0)


def steady(clock=None):
    """The steady clock in the place of the wall's; another clock (a test's) stays."""
    return steady_clock() if clock is None or clock is time.time else clock


def slept():
    """How long this machine has been asleep since it started, in seconds."""
    return time.clock_gettime(time.CLOCK_BOOTTIME) - time.monotonic()
