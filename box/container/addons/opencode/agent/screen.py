"""The screen adapter of OpenCode (docs/addons.md, "Hooks"; the interface is in the one of Claude Code). OpenCode says its state itself (OSC 7501). What it
does not say is that an Enter did nothing: one that has just opened takes the text and ignores the Enter until its models are loaded, and the message
stays in its box. Measured with 2.7.0. Standard library only.
"""
_SIDE, _FOOT = "┃", "╹▀▀▀"
_PASTED = "[Pasted"   # what the box shows for a long text pasted into it


def input_box(rows, lenient=False):
    """The text of the input box: the rows beside the bar that ends in the last foot, without the line of the mode and the model. None: no box."""
    foot = max((i for i, r in enumerate(rows) if r.lstrip().startswith(_FOOT)), default=None)
    if foot is None:
        return None
    left = rows[foot].index(_FOOT)
    right = left + len(rows[foot][left:].split(" ")[0])   # a side panel may stand at its right
    top = foot
    while top and rows[top - 1][left:left + 1] == _SIDE and not rows[top - 1][:left].strip():
        top -= 1
    text = [r[left + 1:right].strip() for r in rows[top:foot]]
    return "\n".join(text[:-1]).strip("\n")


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
