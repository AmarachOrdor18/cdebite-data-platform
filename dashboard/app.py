"""CDEBite management dashboard. Open http://localhost:8501"""

import pandas as pd
import streamlit as st

from charts import bars, columns, line
from data import load_all

st.set_page_config(page_title="CDEBite dashboard", layout="wide")
st.title("CDEBite: profit, deliveries and promos")

data = load_all()
profit, delivery, coverage = data["profit"], data["delivery"], data["coverage"]
promos, funnel, checks = data["promos"], data["funnel"], data["checks"]

if profit.empty:
    st.warning("There are no delivered orders in MARTS yet. Run the Airflow pipeline first.")
    st.stop()

# ---------- Filters ----------
first_day, last_day = delivery["order_date"].min(), delivery["order_date"].max()
left, right = st.columns([1, 2])
days = left.date_input("Dates", (first_day, last_day), first_day, last_day)
cities = sorted(delivery["city"].dropna().unique())
chosen = right.multiselect("Cities", cities, placeholder="All cities")
if len(days) < 2:
    st.info("Pick an end date as well.")
    st.stop()


def keep(table: pd.DataFrame, date_column: str) -> pd.DataFrame:
    dates = pd.to_datetime(table[date_column]).dt.date
    table = table[(dates >= days[0]) & (dates <= days[1])]
    return table[table["city"].isin(chosen)] if chosen else table


def euros(amount: float, decimals: int = 0) -> str:
    return f"{'-' if amount < 0 else ''}€{abs(amount):,.{decimals}f}"


def share(part: float, whole: float) -> float:
    return part / whole if whole else 0.0


profit, delivery = keep(profit, "order_date"), keep(delivery, "order_date")
coverage, funnel = keep(coverage, "hour_start"), keep(funnel, "session_date")
checks = keep(checks, "order_date")

# ---------- Headline numbers ----------
delivered = profit["delivered_orders"].sum()
margin = profit["net_contribution_margin"].sum()
orders = delivery["orders"].sum()
late, done = delivery["late_orders"].sum(), delivery["delivered_orders"].sum()

boxes = st.columns(5)
boxes[0].metric("Delivered orders", f"{delivered:,.0f}")
boxes[1].metric("Net contribution margin", euros(margin))
boxes[2].metric("Margin per order", euros(share(margin, delivered), 2))
boxes[3].metric("Late deliveries", f"{share(late, done):.1%}")
boxes[4].metric("Cancelled orders", f"{share(delivery['cancelled_orders'].sum(), orders):.1%}")

if not delivered:
    st.info("No delivered orders for this choice of dates and cities.")
    st.stop()

tab_profit, tab_delivery, tab_promo, tab_checks = st.tabs(
    ["Profit", "Deliveries", "Promos and app", "Data checks"]
)

# ---------- 1. Which orders make money? ----------
with tab_profit:
    losing = profit["loss_making_orders"].sum()
    st.subheader(f"{share(losing, delivered):.0%} of delivered orders lose money")
    missing = share(profit["orders_without_courier_cost"].sum(), delivered)
    if missing > 0.05:
        st.warning(
            f"{missing:.0%} of these orders match no courier shift, so their courier cost is "
            "missing and their margin looks better than it is."
        )
    parts = pd.DataFrame(
        {
            "part": [
                "Commission",
                "Delivery fees",
                "Discounts",
                "Refunds",
                "Courier cost",
                "Margin",
            ],
            "euros": [
                profit["commission_revenue"].sum(),
                profit["delivery_fees"].sum(),
                -profit["discounts"].sum(),
                -profit["refunds"].sum(),
                -profit["courier_cost"].sum(),
                margin,
            ],
        }
    )
    a, b = st.columns(2)
    a.altair_chart(
        bars(
            parts,
            "part",
            "euros",
            ",.0f",
            "Where the margin comes from (€)",
            order=list(parts["part"]),
        ),
        width="stretch",
    )

    def per_order(column: str) -> pd.DataFrame:
        sums = profit.groupby(column)[["net_contribution_margin", "delivered_orders"]].sum()
        sums["margin_per_order"] = sums["net_contribution_margin"] / sums["delivered_orders"]
        return sums.reset_index()

    b.altair_chart(
        bars(per_order("city"), "city", "margin_per_order", ",.2f", "Margin per order by city (€)"),
        width="stretch",
    )
    promo_use = per_order("used_promo")
    promo_use["promo"] = promo_use["used_promo"].map({True: "With a promo", False: "No promo"})
    b.altair_chart(
        bars(promo_use, "promo", "margin_per_order", ",.2f", "Margin per order by promo use (€)"),
        width="stretch",
    )
    daily = profit.groupby("order_date")["net_contribution_margin"].sum().reset_index()
    st.altair_chart(
        line(daily, "order_date", "net_contribution_margin", ",.0f", "Margin per day (€)"),
        width="stretch",
    )

# ---------- 2. Why are deliveries late? ----------
with tab_delivery:
    reasons = pd.DataFrame(
        {
            "reason": [
                "Restaurant preparation",
                "Courier transit",
                "Slow acceptance",
                "No single cause",
            ],
            "late_orders": [
                delivery["late_restaurant_preparation"].sum(),
                delivery["late_courier_transit"].sum(),
                delivery["late_slow_acceptance"].sum(),
                delivery["late_no_single_cause"].sum(),
            ],
        }
    )
    top = reasons.loc[reasons["late_orders"].idxmax()]
    if late:
        st.subheader(f"{top['reason']} causes {share(top['late_orders'], late):.0%} of late orders")
    else:
        st.subheader("No late orders")
    a, b = st.columns(2)
    a.altair_chart(
        bars(reasons, "reason", "late_orders", ",.0f", "Late orders by main reason"),
        width="stretch",
    )
    hours = delivery.groupby("order_hour")[["late_orders", "delivered_orders"]].sum().reset_index()
    hours = hours[hours["delivered_orders"] > 0]
    hours["late_rate"] = hours["late_orders"] / hours["delivered_orders"]
    b.altair_chart(
        columns(hours, "order_hour", "late_rate", ".0%", "Late rate by hour", "Hour of day (UTC)"),
        width="stretch",
    )
    gaps = coverage[coverage["is_coverage_gap"].astype(bool)]
    st.metric(
        "Orders placed when no courier was on shift in that city", f"{gaps['orders'].sum():,.0f}"
    )
    food = delivery.groupby("cuisine_type")[["late_orders", "delivered_orders"]].sum().reset_index()
    food = food[food["delivered_orders"] > 0]
    food["late_rate"] = food["late_orders"] / food["delivered_orders"]
    st.altair_chart(
        bars(food, "cuisine_type", "late_rate", ".0%", "Late rate by cuisine"), width="stretch"
    )

# ---------- 3. Do promos work, and where do people leave? ----------
with tab_promo:
    steps = ["opened_app", "viewed_restaurant", "added_to_cart", "started_checkout", "placed_order"]
    names = ["Opened app", "Viewed restaurant", "Added to cart", "Started checkout", "Placed order"]
    counts = [funnel[step].sum() for step in steps]
    lost = [counts[i] - counts[i + 1] for i in range(4)]
    if share(counts[0] - counts[4], counts[0]) >= 0.01:
        worst = lost.index(max(lost))
        st.subheader(
            f"Most people leave after '{names[worst]}': "
            f"{share(lost[worst], counts[worst]):.0%} of sessions stop there"
        )
        st.altair_chart(
            bars(
                pd.DataFrame({"step": names, "sessions": counts}),
                "step",
                "sessions",
                ",.0f",
                "Sessions that reached each step",
                order=names,
            ),
            width="stretch",
        )
    else:
        # Every session ends in an order, so the app data cannot show who left early.
        # Show what the data can answer: what happens after the order.
        ends = {
            "Delivered": done,
            "Not finished": orders - done - delivery["cancelled_orders"].sum(),
            "Cancelled": delivery["cancelled_orders"].sum(),
        }
        st.subheader(
            f"{share(orders - done, orders):.0%} of placed orders were not marked as delivered"
        )
        st.altair_chart(
            bars(
                pd.DataFrame({"outcome": list(ends), "orders": list(ends.values())}),
                "outcome",
                "orders",
                ",.0f",
                "What happens after an order is placed",
                order=list(ends),
            ),
            width="stretch",
        )
        st.info(
            "The app data only holds sessions that ended in an order. It cannot show where "
            "people leave the app before they order."
        )
    st.caption(
        "The promo results below cover all dates and cities. The filters do not change them."
    )
    a, b = st.columns(2)
    a.altair_chart(
        bars(
            promos.assign(rate=promos["repeat_rate_30d_pct"] / 100),
            "promo_code",
            "rate",
            ".0%",
            "Customers who ordered again within 30 days",
        ),
        width="stretch",
    )
    b.altair_chart(
        bars(promos, "promo_code", "net_contribution_margin", ",.0f", "Margin on promo orders (€)"),
        width="stretch",
    )
    st.dataframe(promos, hide_index=True, width="stretch")

# ---------- 4. Where do the systems disagree? ----------
with tab_checks:
    st.subheader(f"{len(checks):,} orders where the systems disagree")
    if len(checks):
        issues = checks.groupby("issue").size().reset_index(name="orders")
        st.altair_chart(
            bars(issues, "issue", "orders", ",.0f", "Orders by problem"), width="stretch"
        )
        st.dataframe(checks, hide_index=True, width="stretch")

st.caption(
    "Margin = commission + delivery fee - discount - approved refunds - courier shift share - peak "
    "bonus. Late = more than 45 minutes. Card fees are not included. Times are UTC."
)
