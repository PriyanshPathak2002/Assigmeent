-- Seed data: 150 bookings spread across cities/orgs/statuses, plus a
-- handful of events for roughly a third of the bookings.

DO $$
DECLARE
    v_orgs   UUID[] := ARRAY[
        gen_random_uuid(), gen_random_uuid(), gen_random_uuid(),
        gen_random_uuid(), gen_random_uuid()
    ];
    v_cities TEXT[] := ARRAY['delhi', 'mumbai', 'bangalore', 'goa', 'jaipur'];
    v_status TEXT[] := ARRAY['confirmed', 'cancelled', 'pending', 'completed'];
    v_booking_id UUID;
    i INT;
BEGIN
    FOR i IN 1..150 LOOP
        v_booking_id := gen_random_uuid();

        INSERT INTO hotel_bookings (
            id, org_id, hotel_id, city, checkin_date, checkout_date,
            amount, status, created_at
        )
        VALUES (
            v_booking_id,
            v_orgs[1 + floor(random() * array_length(v_orgs, 1))::int],
            'hotel-' || (1 + floor(random() * 20)::int),
            v_cities[1 + floor(random() * array_length(v_cities, 1))::int],
            CURRENT_DATE + (floor(random() * 60)::int || ' days')::interval,
            CURRENT_DATE + (floor(random() * 60 + 1)::int || ' days')::interval,
            round((500 + random() * 15000)::numeric, 2),
            v_status[1 + floor(random() * array_length(v_status, 1))::int],
            -- spread creation dates over the last ~60 days so the "last 30
            -- days" filter in the target query actually has a realistic mix
            now() - (floor(random() * 60)::int || ' days')::interval
        );

        -- roughly 1 in 3 bookings gets a couple of lifecycle events
        IF random() < 0.33 THEN
            INSERT INTO booking_events (booking_id, event_type, payload, created_at)
            VALUES
                (v_booking_id, 'booking_created', jsonb_build_object('source', 'web'), now()),
                (v_booking_id, 'payment_captured', jsonb_build_object('method', 'card'), now());
        END IF;
    END LOOP;
END $$;
