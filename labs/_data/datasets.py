"""Dataset options for DSBA 6910.

Students choose one of these in Week 1 and carry it through every lab and the
capstone. Each is a Charlotte-area operational feed from a different business,
and each has its **own schema** — different column names, different column
counts, different units. Your pipeline is genuinely yours; you cannot lift a
classmate's SQL unchanged.

What the four have in common is a set of *roles*. Every feed identifies its
events, stamps when they started and ended, measures something physical,
charges money, classifies the event, locates it, and carries operator free text.
Recognising those roles in an unfamiliar schema is the actual skill — a platform
team onboarding a new source does exactly this before writing a line of SQL.

The `roles` map below is published in the manifest, and the lab harness exports
it as LAB_COL_* so the reference solutions work against any of the four.
"""

PLACES = ["the arena", "campus", "the light rail station", "the hospital",
          "a hotel downtown", "the stadium", "the convention center"]
ROADS = ["I-77", "I-85", "Independence Blvd", "Tryon St", "Billy Graham Pkwy",
         "South Blvd", "Providence Rd"]

DATASETS = {
    "mobility": {
        "client": "Queen City Mobility",
        "blurb": "Rideshare trips across Charlotte.",
        "event": "trip",
        "quantity_unit": "miles",
        # Column order is the file's column order.
        "columns": [
            "trip_id", "pickup_datetime", "dropoff_datetime", "passenger_count",
            "trip_distance_mi", "fare_amount", "payment_type", "pickup_zone",
            "driver_notes",
        ],
        "roles": {
            "id": "trip_id", "start": "pickup_datetime", "end": "dropoff_datetime",
            "quantity": "trip_distance_mi", "amount": "fare_amount",
            "category": "payment_type", "zone": "pickup_zone", "text": "driver_notes",
        },
        "extra": {},                      # no columns beyond the roles + party
        "party_column": "passenger_count",
        "quantity_lognorm": (0.9, 0.6), "quantity_bounds": (0.3, 48.0),
        "rate_range": (1.9, 2.9), "base_amount": 2.75,
        "minutes_per_unit": (2.2, 4.0),
        "categories": [("card", 72), ("cash", 19), ("wallet", 9)],
        "zones": [
            ("Uptown", 18), ("University City", 12), ("South End", 11), ("SouthPark", 9),
            ("NoDa", 8), ("Plaza Midwood", 7), ("Dilworth", 6), ("Ballantyne", 6),
            ("Myers Park", 5), ("Steele Creek", 5), ("Matthews", 4), ("Huntersville", 4),
            ("Concord Mills", 3), ("CLT Airport", 12),
        ],
        "late_zone": "River District",
        "notes": [
            "Passenger requested a stop at {place}.",
            "Heavy traffic on {road}; rerouted.",
            "Driver waited {n} minutes at pickup.",
            "Clean ride, no issues reported.",
            "Passenger left an item; returned via lost and found.",
            "Card reader failed, settled in app.",
            "Airport queue was long at {road}.",
            "Rider reported the AC was not working.",
            "Short hop to {place}.",
            "Surge pricing applied during the {road} closure.",
            "Wheelchair accessible vehicle requested.",
        ],
    },
    "energy": {
        "client": "Carolina Charge Network",
        "blurb": "Public EV charging sessions across Charlotte.",
        "event": "charging session",
        "quantity_unit": "kWh",
        "columns": [
            "session_id", "plug_in_time", "unplug_time", "connector_type",
            "energy_kwh", "session_cost", "tariff_plan", "station_zone",
            "station_id", "operator_notes",
        ],
        "roles": {
            "id": "session_id", "start": "plug_in_time", "end": "unplug_time",
            "quantity": "energy_kwh", "amount": "session_cost",
            "category": "tariff_plan", "zone": "station_zone", "text": "operator_notes",
        },
        # Columns the roles do not cover. The labs ignore them; noticing that a
        # feed carries more than your model needs is part of the job.
        "extra": {"connector_type": ["ccs", "chademo", "j1772", "nacs"],
                  "station_id": "id:ST-{:05d}"},
        "party_column": None,
        "quantity_lognorm": (2.9, 0.5), "quantity_bounds": (1.5, 120.0),
        "rate_range": (0.28, 0.52), "base_amount": 1.00,
        "minutes_per_unit": (1.1, 2.4),
        "categories": [("residential", 34), ("commercial", 48), ("fleet", 18)],
        "zones": [
            ("Uptown Deck", 15), ("University City", 13), ("South End", 12),
            ("SouthPark Mall", 11), ("NoDa", 7), ("Ballantyne", 9), ("Dilworth", 5),
            ("Steele Creek", 6), ("Matthews", 5), ("Huntersville", 5),
            ("Concord Mills", 4), ("CLT Airport", 8),
        ],
        "late_zone": "River District Hub",
        "notes": [
            "Session ended early; driver unplugged at {n} minutes.",
            "Connector reported a fault and was reset.",
            "Charge completed to 80% state of charge.",
            "Payment terminal offline; billed to account.",
            "Stall blocked by a non-EV; relocated to another bay.",
            "Cable damage reported near {place}.",
            "Throttled output during peak demand on the {road} circuit.",
            "Idle fee applied after charging completed.",
            "Routine session, no faults logged.",
            "Firmware update applied before the session.",
        ],
    },
    "logistics": {
        "client": "Piedmont Parcel",
        "blurb": "Last-mile parcel deliveries across Charlotte.",
        "event": "delivery",
        "quantity_unit": "kilograms",
        "columns": [
            "shipment_id", "picked_up_at", "delivered_at", "parcel_count",
            "weight_kg", "shipping_charge", "service_level", "origin_zone",
            "courier_id", "exception_notes",
        ],
        "roles": {
            "id": "shipment_id", "start": "picked_up_at", "end": "delivered_at",
            "quantity": "weight_kg", "amount": "shipping_charge",
            "category": "service_level", "zone": "origin_zone",
            "text": "exception_notes",
        },
        "extra": {"courier_id": "id:CR-{:04d}"},
        "party_column": "parcel_count",
        "quantity_lognorm": (0.6, 0.8), "quantity_bounds": (0.1, 68.0),
        "rate_range": (0.9, 1.8), "base_amount": 4.25,
        "minutes_per_unit": (3.0, 9.0),
        "categories": [("ground", 63), ("express", 27), ("same_day", 10)],
        "zones": [
            ("Uptown", 14), ("University City", 12), ("South End", 10),
            ("SouthPark", 10), ("NoDa", 7), ("Plaza Midwood", 6), ("Dilworth", 6),
            ("Ballantyne", 8), ("Steele Creek", 7), ("Matthews", 6),
            ("Huntersville", 6), ("Concord", 5), ("Pineville", 5),
        ],
        "late_zone": "River District",
        "notes": [
            "Left with a neighbour at {place}.",
            "Signature required; recipient not home.",
            "Delivery delayed by construction on {road}.",
            "Package reported damaged on arrival.",
            "Access code needed for the building at {place}.",
            "Held at facility for {n} hours awaiting reattempt.",
            "Delivered to the front desk.",
            "Address correction applied in transit.",
            "Routine delivery, no exceptions.",
            "Refused by recipient; returned to depot.",
        ],
    },
    "health": {
        "client": "Mecklenburg Community Clinics",
        "blurb": "Outpatient clinic visits across Charlotte. Entirely synthetic.",
        "event": "visit",
        "quantity_unit": "minutes",
        "columns": [
            "encounter_id", "arrived_at", "departed_at", "visit_minutes",
            "billed_amount", "visit_type", "clinic_zone", "provider_id",
            "encounter_notes",
        ],
        "roles": {
            "id": "encounter_id", "start": "arrived_at", "end": "departed_at",
            "quantity": "visit_minutes", "amount": "billed_amount",
            "category": "visit_type", "zone": "clinic_zone",
            "text": "encounter_notes",
        },
        "extra": {"provider_id": "id:PR-{:04d}"},
        "party_column": None,             # a visit has no party size
        "quantity_lognorm": (3.0, 0.45), "quantity_bounds": (5.0, 180.0),
        "rate_range": (1.4, 3.6), "base_amount": 35.00,
        "minutes_per_unit": (1.0, 1.0),
        "categories": [("routine", 58), ("urgent", 26), ("follow_up", 16)],
        "zones": [
            ("Uptown Clinic", 13), ("University City", 14), ("South End", 9),
            ("SouthPark", 9), ("NoDa", 6), ("Plaza Midwood", 6), ("Dilworth", 7),
            ("Ballantyne", 8), ("Steele Creek", 8), ("Matthews", 7),
            ("Huntersville", 7), ("Concord", 6),
        ],
        "late_zone": "River District Clinic",
        "notes": [
            "Patient arrived {n} minutes late; visit shortened.",
            "Referred to a specialist for follow-up.",
            "Interpreter services requested at {place}.",
            "Routine visit, no complications noted.",
            "Follow-up scheduled in two weeks.",
            "Insurance verification pending at check-in.",
            "Patient rescheduled after a delay on {road}.",
            "Vitals recorded; no further action.",
            "Walk-in triaged to urgent care.",
            "Records transferred from an outside provider.",
        ],
    },
}

# Every dataset must fill these roles; the labs are written against them.
ROLES = ["id", "start", "end", "quantity", "amount", "category", "zone", "text"]
