def clamp(value, lower, upper):
    if lower > upper:
        raise ValueError("Invalid range")
    return min(upper, max(lower, value))
