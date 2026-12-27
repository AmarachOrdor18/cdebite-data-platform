"""Three small chart helpers, so every chart looks the same."""

import altair as alt
import pandas as pd

BLUE, RED = "#257de0", "#dc3c3d"
AXIS = alt.Axis(grid=False, domain=False, ticks=False, labelLimit=220, title=None)


def bars(data: pd.DataFrame, label: str, value: str, fmt: str, title: str, order=None):
    """Horizontal bars with the number at the end. A value below zero is red.

    Biggest first, unless you give the order yourself.
    """
    order = order or list(data.sort_values(value, ascending=False)[label])
    base = alt.Chart(data, title=title).encode(
        y=alt.Y(f"{label}:N", sort=order, axis=AXIS),
        x=alt.X(f"{value}:Q", axis=None, scale=alt.Scale(padding=45)),
        tooltip=[alt.Tooltip(f"{label}:N"), alt.Tooltip(f"{value}:Q", format=fmt)],
    )
    color = alt.condition(alt.datum[value] < 0, alt.value(RED), alt.value(BLUE))
    marks = base.mark_bar(size=22, cornerRadiusEnd=4).encode(color=color)
    above = base.transform_filter(alt.datum[value] >= 0).mark_text(align="left", dx=5, fontSize=13)
    below = base.transform_filter(alt.datum[value] < 0).mark_text(align="right", dx=-5, fontSize=13)
    text = alt.Text(f"{value}:Q", format=fmt)
    return (marks + above.encode(text=text) + below.encode(text=text)).properties(
        height=alt.Step(36)
    )


def line(data: pd.DataFrame, date: str, value: str, fmt: str, title: str):
    base = alt.Chart(data, title=title).encode(
        x=alt.X(f"{date}:T", axis=alt.Axis(grid=False, format="%d %b", title=None)),
        y=alt.Y(f"{value}:Q", axis=alt.Axis(format=fmt, title=None, tickCount=5)),
        tooltip=[
            alt.Tooltip(f"{date}:T", format="%d %b %Y"),
            alt.Tooltip(f"{value}:Q", format=fmt),
        ],
    )
    return (
        base.mark_line(color=BLUE, strokeWidth=2) + base.mark_point(size=120, opacity=0)
    ).properties(height=260)


def columns(data: pd.DataFrame, label: str, value: str, fmt: str, title: str, label_title: str):
    """Upright bars, for hours of the day."""
    return (
        alt.Chart(data, title=title)
        .mark_bar(color=BLUE, cornerRadiusEnd=4)
        .encode(
            x=alt.X(f"{label}:O", axis=alt.Axis(labelAngle=0, title=label_title)),
            y=alt.Y(f"{value}:Q", axis=alt.Axis(format=fmt, title=None, tickCount=5)),
            tooltip=[alt.Tooltip(f"{label}:O"), alt.Tooltip(f"{value}:Q", format=fmt)],
        )
        .properties(height=260)
    )
