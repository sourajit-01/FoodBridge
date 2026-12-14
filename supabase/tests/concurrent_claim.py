"""Race two verified receivers against the same listing in a disposable Supabase database."""

import os
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from threading import Barrier
from uuid import uuid4

import psycopg
from psycopg.types.json import Jsonb


def command(connection, user_id, action, payload):
    connection.execute("select set_config('request.jwt.claim.sub', %s, true)", (str(user_id),))
    return connection.execute("select public.fb_write(%s, %s)", (action, Jsonb(payload))).fetchone()[0]


def main():
    url = os.environ["TEST_DATABASE_URL"]
    donor, first, second, donation = (uuid4() for _ in range(4))
    now = datetime.now(timezone.utc)
    barrier = Barrier(2, timeout=15)

    def claim(receiver):
        try:
            with psycopg.connect(url, connect_timeout=10) as session:
                session.execute("set local role authenticated")
                barrier.wait()
                command(session, receiver, "request", {"id": str(donation), "quantity": 10})
            return "claimed"
        except psycopg.errors.RaiseException as error:
            if "unavailable" not in str(error):
                raise
            return "unavailable"

    try:
        with psycopg.connect(url, connect_timeout=10) as setup:
            for account, role in [(donor, "donor"), (first, "ngo"), (second, "ngo")]:
                setup.execute("insert into auth.users(id,email) values (%s,%s)", (account, f"{account}@example.invalid"))
                command(setup, account, "setup", {"name": f"Test {role}", "area": "Test City", "role": role})
                if role == "ngo":
                    setup.execute(
                        "insert into public.organizations(owner_id,name,area,address,verified) values (%s,'Test NGO','Test City','Test address',true)",
                        (account,),
                    )
            command(setup, donor, "publish", {
                "id": str(donation), "title": "Concurrent claim test", "description": "Test listing",
                "category": "Prepared meals", "vegetarian": True, "quantity": 30, "unit": "servings",
                "storage": "Chilled", "packaging": "Sealed", "ingredients": "Rice", "allergens": "None declared",
                "declared": True, "area": "Test City", "address": "Test address", "contact": "Test contact",
                "prepared": (now - timedelta(hours=1)).isoformat(), "ready": now.isoformat(),
                "deadline": (now + timedelta(hours=1)).isoformat(),
            })
        with ThreadPoolExecutor(max_workers=2) as pool:
            outcomes = list(pool.map(claim, [first, second]))
        assert sorted(outcomes) == ["claimed", "unavailable"], outcomes
        with psycopg.connect(url, connect_timeout=10) as verify:
            count = verify.execute(
                "select count(*) from public.donation_requests where donation_id=%s and status='pending'", (donation,),
            ).fetchone()[0]
            assert count == 1, count
        print("Exactly one receiver claimed the donation across two independent connections.")
    finally:
        with psycopg.connect(url, connect_timeout=10) as cleanup:
            cleanup.execute("delete from public.food_donations where id=%s", (donation,))
            cleanup.execute("delete from auth.users where id=any(%s)", ([donor, first, second],))


if __name__ == "__main__":
    main()
