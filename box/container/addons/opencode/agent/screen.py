"""The screen adapter of OpenCode (docs/addons.md, "Hooks"; the interface is in the one of Claude Code). OpenCode says its state itself (OSC 7501). What it
does not say is that it is not ready: until its models are loaded an Enter does nothing, or opens the list of providers, and the message is lost. Measured with 2.7.0. Standard library only.
"""
_SIDE, _FOOT = "┃", "╹▀▀▀"
_PASTED = "[Pasted"   # what the box shows for a long text pasted into it


def _inside(rows):
    """The rows beside the bar that ends in the last foot; the last of them is the line of the mode and the model. None: no box."""
    foot = max((i for i, r in enumerate(rows) if r.lstrip().startswith(_FOOT)), default=None)
    if foot is None:
        return None
    left = rows[foot].index(_FOOT)
    right = left + len(rows[foot][left:].split(" ")[0])   # a side panel may stand at its right
    top = foot
    while top and rows[top - 1][left:left + 1] == _SIDE and not rows[top - 1][:left].strip():
        top -= 1
    return [r[left + 1:right].strip() for r in rows[top:foot]]


def input_box(rows, lenient=False):
    """The text of the input box. None: no box."""
    text = _inside(rows)
    return None if text is None else "\n".join(text[:-1]).strip("\n")


def ready(rows):
    """Does it have the model that a message goes to? None when no box is on the screen."""
    text = _inside(rows)
    return None if text is None else bool(text and text[-1]) and "No provider" not in text[-1]


def submitted(rows, tail):
    """After an Enter: did the text whose last characters are `tail` leave the input box? None when no box is on the screen."""
    box = input_box(rows)
    return None if box is None else not (tail in box or _PASTED in box)


def state(rows):
    """busy, idle or unknown: only when it said none."""
    used = [r for r in rows if r.strip()]
    if any("esc interrupt" in r for r in used[-3:]):
        return "busy"
    return "idle" if input_box(rows) is not None else "unknown"
