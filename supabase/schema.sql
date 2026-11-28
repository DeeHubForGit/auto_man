-- =====================================================================
-- AUTO MAN DRIVING SCHOOL - DATABASE SCHEMA
-- =====================================================================
-- Generated FROM pg_dump and consolidated with required Auto-Man Storage configuration
-- Includes public schema elements plus the service category icon Storage bucket and policies
-- Excludes unrelated auth, graphql, pgbouncer, realtime, storage, and vault schema objects
-- =====================================================================

-- =====================================================================
-- EXTENSIONS
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;

-- =====================================================================
-- ENUMS
-- =====================================================================

CREATE TYPE public.booking_status AS ENUM (
    'confirmed',
    'completed',
    'cancelled',
    'no_show'
);

CREATE TYPE public.msg_status AS ENUM (
    'pending',
    'sent',
    'delivered',
    'failed'
);

CREATE TYPE public.booking_time_mode AS ENUM (
    'offered_start_times',
    'entered_start_time'
);

-- =====================================================================
-- CORE TABLES
-- =====================================================================

-- Client table: stores customer information
CREATE TABLE public.client (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    email text NOT NULL,
    first_name text,
    last_name text,
    mobile text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    learner_permit_number text,
    date_of_birth date,
    address text,
    usual_pickup_location text,
    emergency_contact_name text,
    emergency_contact_phone text,
    medical_conditions text,
    is_anxious_nervous boolean DEFAULT false,
    is_beginner boolean DEFAULT false,
    is_senior boolean DEFAULT false,
    learning_needs_other text,
    notes text,
    is_admin boolean DEFAULT false NOT NULL,
    intake_completed boolean DEFAULT false,
    intake_step integer DEFAULT 1 NOT NULL,
    is_test boolean DEFAULT false NOT NULL,
    password_changed_at timestamp with time zone,
    stripe_customer_id text,
    stripe_default_payment_method_id text,
    CONSTRAINT intake_step_range CHECK ((intake_step >= 1) AND (intake_step <= 3))
);

COMMENT ON COLUMN public.client.usual_pickup_location IS 'Optional usual lesson pickup address. Booking pickup locations may differ.';
COMMENT ON COLUMN public.client.intake_completed IS 'Tracks whether client has completed the intake form (permit/licence AND medical conditions)';
COMMENT ON COLUMN public.client.intake_step IS 'Current step in intake form (1-3). Allows resuming intake across devices.';
COMMENT ON COLUMN public.client.is_test IS 'Marks this client as a test client for testing purposes. Test bookings will not trigger SMS/email notifications.';
COMMENT ON COLUMN public.client.password_changed_at IS 'Timestamp of last password change. Used to invalidate sessions issued before password change.';
COMMENT ON COLUMN public.client.stripe_customer_id IS 'Stripe customer ID for this client';
COMMENT ON COLUMN public.client.stripe_default_payment_method_id IS 'Default saved Stripe payment method ID for this client';

-- Service category table: organizes services into categories
CREATE TABLE public.service_category (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    name text NOT NULL,
    sort_order integer,
    is_active boolean DEFAULT true NOT NULL,
    icon_path text,
    message_text text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);

COMMENT ON COLUMN public.service_category.icon_path IS 'Supabase Storage object path for the uploaded icon image (e.g. service-categories/{uuid}/{filename}). Null if no icon is uploaded.';

-- Service Type table: operational grouping for services
CREATE TABLE public.service_type (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    name text NOT NULL,
    sort_order integer,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT service_type_name_check CHECK ((length(trim(name)) > 0))
);

COMMENT ON TABLE public.service_type IS 'Operational grouping for services, such as Automatic or Manual.';

-- Service table: defines available driving lesson services
CREATE TABLE public.service (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    code text NOT NULL,
    name text NOT NULL,
    short_name text,
    description text,
    duration_minutes integer NOT NULL,
    price_cents integer NOT NULL,
    is_active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    google_booking_url text,
    sort_order integer,
    service_category_id uuid,
    service_type_id uuid,
    booking_time_mode public.booking_time_mode DEFAULT 'offered_start_times'::public.booking_time_mode NOT NULL,
    CONSTRAINT service_google_booking_url_format CHECK (((google_booking_url IS NULL) OR (google_booking_url ~ '^https://calendar\.app\.google/[A-Za-z0-9]+$'::text)))
);

COMMENT ON COLUMN public.service.short_name IS 'Compact service label for SMS and space-constrained UI, e.g. Auto – 1 hr.';
COMMENT ON COLUMN public.service.service_category_id IS 'Optional category grouping for this service';
COMMENT ON COLUMN public.service.service_type_id IS 'Optional operational service type, such as Automatic or Manual.';
COMMENT ON COLUMN public.service.booking_time_mode IS 'Controls how booking start time is selected: offered_start_times or entered_start_time';

-- Business Hours table: defines global operating hours
CREATE TABLE public.business_hours (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    day_of_week integer NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT business_hours_day_of_week_check CHECK ((day_of_week >= 0) AND (day_of_week <= 6)),
    CONSTRAINT business_hours_time_check CHECK (end_time > start_time)
);

COMMENT ON TABLE public.business_hours IS 'Defines the global operating periods for each day of the week. A day may contain multiple non-overlapping periods.';
COMMENT ON COLUMN public.business_hours.day_of_week IS 'Day of week where 0 = Sunday and 6 = Saturday.';
COMMENT ON COLUMN public.business_hours.start_time IS 'Start of the business operating period.';
COMMENT ON COLUMN public.business_hours.end_time IS 'End of the business operating period.';

-- Booking Settings table: centralized booking configuration
CREATE TABLE public.booking_settings (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    business_timezone text DEFAULT 'Australia/Melbourne'::text NOT NULL,
    minimum_notice_minutes integer DEFAULT 240 NOT NULL,
    maximum_booking_days_ahead integer DEFAULT 60 NOT NULL,
    booking_buffer_minutes integer DEFAULT 15 NOT NULL,
    payment_hold_minutes integer DEFAULT 15 NOT NULL,
    default_slot_interval_minutes integer DEFAULT 15 NOT NULL,
    cancellation_cutoff_minutes integer DEFAULT 1440 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT booking_settings_timezone_check CHECK ((business_timezone <> ''::text)),
    CONSTRAINT booking_settings_minimum_notice_check CHECK ((minimum_notice_minutes >= 0)),
    CONSTRAINT booking_settings_maximum_days_check CHECK ((maximum_booking_days_ahead > 0)),
    CONSTRAINT booking_settings_buffer_check CHECK ((booking_buffer_minutes >= 0)),
    CONSTRAINT booking_settings_payment_hold_check CHECK ((payment_hold_minutes > 0)),
    CONSTRAINT booking_settings_slot_interval_check CHECK ((default_slot_interval_minutes > 0)),
    CONSTRAINT booking_settings_cancellation_check CHECK ((cancellation_cutoff_minutes >= 0))
);

COMMENT ON TABLE public.booking_settings IS 'Singleton table storing centralized booking configuration. Only one row should exist.';
COMMENT ON COLUMN public.booking_settings.business_timezone IS 'Business operating timezone (e.g., Australia/Melbourne)';
COMMENT ON COLUMN public.booking_settings.minimum_notice_minutes IS 'Minimum notice required before booking start time (default 240 = 4 hours)';
COMMENT ON COLUMN public.booking_settings.maximum_booking_days_ahead IS 'Maximum days in advance bookings can be made (default 60)';
COMMENT ON COLUMN public.booking_settings.booking_buffer_minutes IS 'Buffer time between bookings to prevent back-to-back scheduling (default 15)';
COMMENT ON COLUMN public.booking_settings.payment_hold_minutes IS 'How long to hold an unpaid booking slot before releasing (default 15)';
COMMENT ON COLUMN public.booking_settings.default_slot_interval_minutes IS 'Time interval for available booking slots (default 15)';
COMMENT ON COLUMN public.booking_settings.cancellation_cutoff_minutes IS 'Cutoff time before lesson when cancellation/reschedule is not allowed (default 1440 = 24 hours)';

-- Resource table: bookable resources (instructors, vehicles, etc.)
CREATE TABLE public.resource (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    name text NOT NULL,
    resource_type text NOT NULL,
    email text,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT resource_name_check CHECK ((length(trim(name)) > 0)),
    CONSTRAINT resource_type_check CHECK ((length(trim(resource_type)) > 0))
);

COMMENT ON TABLE public.resource IS 'Person or item that can provide a service or be booked.';
COMMENT ON COLUMN public.resource.resource_type IS 'Resource type such as instructor, vehicle, room or equipment.';

-- Availability table: recurring availability rules for resources
CREATE TABLE public.availability (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    resource_id uuid NOT NULL,
    scope text NOT NULL,
    service_type_id uuid,
    service_category_id uuid,
    service_id uuid,
    day_of_week integer NOT NULL,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT availability_scope_check CHECK ((scope = ANY (ARRAY['general'::text, 'type'::text, 'category'::text, 'service'::text]))),
    CONSTRAINT availability_day_of_week_check CHECK ((day_of_week >= 0) AND (day_of_week <= 6)),
    CONSTRAINT availability_time_check CHECK ((start_time < end_time)),
    CONSTRAINT availability_scope_target_check CHECK (
        ((scope = 'general'::text) AND (service_type_id IS NULL) AND (service_category_id IS NULL) AND (service_id IS NULL)) OR
        ((scope = 'type'::text) AND (service_type_id IS NOT NULL) AND (service_category_id IS NULL) AND (service_id IS NULL)) OR
        ((scope = 'category'::text) AND (service_type_id IS NULL) AND (service_category_id IS NOT NULL) AND (service_id IS NULL)) OR
        ((scope = 'service'::text) AND (service_type_id IS NULL) AND (service_category_id IS NULL) AND (service_id IS NOT NULL))
    )
);

COMMENT ON TABLE public.availability IS 'Recurring availability rules for resources, optionally scoped to a service type, category or service.';
COMMENT ON COLUMN public.availability.scope IS 'Explicit availability scope: general, type, category or service.';
COMMENT ON COLUMN public.availability.service_type_id IS 'Required when scope = type; otherwise null.';

-- Availability Exceptions table: date-specific availability changes
CREATE TABLE public.availability_exceptions (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    date date NOT NULL,
    resource_id uuid,
    service_type_id uuid,
    service_category_id uuid,
    service_id uuid,
    start_time time without time zone,
    end_time time without time zone,
    is_available boolean NOT NULL,
    reason text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT availability_exceptions_target_check CHECK (
        ((resource_id IS NULL) AND (service_type_id IS NULL) AND (service_category_id IS NULL) AND (service_id IS NULL) AND (is_available = false)) OR
        ((resource_id IS NOT NULL) AND (num_nonnulls(service_type_id, service_category_id, service_id) <= 1))
    ),
    CONSTRAINT availability_exceptions_time_check CHECK (
        ((is_available IS FALSE) AND (start_time IS NULL) AND (end_time IS NULL)) OR
        ((start_time IS NOT NULL) AND (end_time IS NOT NULL) AND (start_time < end_time))
    )
);

COMMENT ON TABLE public.availability_exceptions IS 'Date-specific additions to or removals from normal recurring availability.';
COMMENT ON COLUMN public.availability_exceptions.is_available IS 'False removes availability. True adds date-specific availability, including outside normal business hours.';
COMMENT ON COLUMN public.availability_exceptions.reason IS 'Free-text reason such as Public holiday, Sick leave or Special working hours.';
COMMENT ON COLUMN public.availability_exceptions.service_type_id IS 'Optional operational Service Type target, such as Automatic or Manual.';

-- Package table: defines lesson packages for bulk purchase
CREATE TABLE public.package (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    name text NOT NULL,
    description text,
    lesson_count integer NOT NULL,
    price_cents integer NOT NULL,
    validity_months integer DEFAULT 12,
    is_active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now()
);

-- Booking table: main booking/appointment records
CREATE TABLE public.booking (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    client_id uuid,
    google_event_id text NOT NULL,
    google_calendar_id text NOT NULL,
    source text DEFAULT 'google'::text NOT NULL,
    service_code text,
    price_cents integer,
    start_time timestamp with time zone NOT NULL,
    end_time timestamp with time zone NOT NULL,
    timezone text DEFAULT 'Australia/Melbourne'::text,
    status public.booking_status DEFAULT 'confirmed'::public.booking_status NOT NULL,
    pickup_location text,
    extended jsonb,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    cancelled_at timestamp with time zone,
    start_date date,
    is_deleted boolean DEFAULT false,
    start_minute timestamp with time zone,
    first_name text,
    last_name text,
    email text,
    mobile text,
    google_booking_url text,
    google_html_link text,
    google_ical_uid text,
    is_booking boolean DEFAULT false,
    event_title text,
    is_cancelled boolean GENERATED ALWAYS AS ((status = 'cancelled'::public.booking_status)) STORED,
    sms_confirm_sent_at timestamp with time zone,
    gcal_sequence integer,
    email_confirm_sent_at timestamp with time zone,
    sms_reminder_sent_at timestamp with time zone,
    refunded boolean DEFAULT false,
    refunded_at timestamp with time zone,
    cancelled_by text,
    refund_eligible boolean,
    is_mobile_valid boolean,
    is_pickup_location_valid boolean,
    validation_checked_at timestamp with time zone,
    pickup_location_issue text,
    pickup_location_suggestion text,
    is_admin_checked boolean DEFAULT false NOT NULL,
    is_paid boolean DEFAULT true,
    is_admin_booking boolean DEFAULT false,
    is_test boolean DEFAULT false NOT NULL,
    is_sms_enabled boolean DEFAULT true NOT NULL,
    is_email_enabled boolean DEFAULT true NOT NULL,
    sms_new_booking_sent_at timestamp with time zone,
    stripe_checkout_session_id text,
    stripe_payment_intent_id text,
    stripe_payment_status text,
    paid_at timestamp with time zone,
    payment_method_summary text,
    CONSTRAINT booking_price_nonneg CHECK (((price_cents IS NULL) OR (price_cents >= 0))),
    CONSTRAINT booking_time_valid CHECK ((end_time > start_time))
);

COMMENT ON COLUMN public.booking.refunded IS 'Whether a refund has been processed for this cancelled booking';
COMMENT ON COLUMN public.booking.refunded_at IS 'Timestamp when the refund was marked as processed';
COMMENT ON COLUMN public.booking.cancelled_by IS 'Email of person who cancelled (client email, admin email, OR NULL for unknown/Google sync)';
COMMENT ON COLUMN public.booking.refund_eligible IS 'Automatically calculated: TRUE IF cancelled 24+ hours before start_time, FALSE IF <24h, NULL IF NOT cancelled';
COMMENT ON COLUMN public.booking.is_mobile_valid IS 'NULL=not checked, TRUE=valid Australian mobile, FALSE=invalid format';
COMMENT ON COLUMN public.booking.is_pickup_location_valid IS 'NULL=not checked, TRUE=valid address, FALSE=invalid/missing';
COMMENT ON COLUMN public.booking.validation_checked_at IS 'Timestamp when validation was last performed';
COMMENT ON COLUMN public.booking.pickup_location_issue IS 'Short code describing the validation issue (e.g. not_found, street_number, suburb_mismatch).';
COMMENT ON COLUMN public.booking.pickup_location_suggestion IS 'Best-guess validated address string from Google Maps API, if available.';
COMMENT ON COLUMN public.booking.is_admin_checked IS 'TRUE when admin has reviewed this booking manually. Automatically reset to FALSE after auto-validation.';
COMMENT ON COLUMN public.booking.is_admin_booking IS 'TRUE when booking was created by admin via create-admin-booking. Identified by extendedProperties.shared.created_by = "admin" during Google Calendar sync.';
COMMENT ON COLUMN public.booking.is_test IS 'Marks this booking as a test booking. Inherited from client.is_test when created via webhook. Test bookings will not trigger SMS/email notifications.';
COMMENT ON COLUMN public.booking.is_sms_enabled IS 'Controls whether SMS notifications are enabled for this booking. Test bookings default to false, real bookings default to true.';
COMMENT ON COLUMN public.booking.is_email_enabled IS 'Controls whether email notifications are enabled for this booking. Test bookings default to false, real bookings default to true.';
COMMENT ON COLUMN public.booking.sms_new_booking_sent_at IS 'Timestamp when the owner notification SMS for a new booking was sent. Used to prevent duplicate alerts.';
COMMENT ON COLUMN public.booking.stripe_checkout_session_id IS 'Stripe Checkout Session ID created for this booking payment. Used to track payment flow and prevent duplicates.';
COMMENT ON COLUMN public.booking.stripe_payment_intent_id IS 'Stripe Payment Intent ID created during checkout. Used for refunds and payment tracking.';
COMMENT ON COLUMN public.booking.stripe_payment_status IS 'Payment status from Stripe: pending, paid, cancelled, failed. Updated by webhook.';
COMMENT ON COLUMN public.booking.paid_at IS 'Timestamp when payment was completed. Set by webhook on successful payment.';
COMMENT ON COLUMN public.booking.payment_method_summary IS 'Safe card summary from Stripe (e.g. "Visa ending 6913 exp 03/2029"). Never stores full card details.';

-- Client credit table: tracks lesson package credits
CREATE TABLE public.client_credit (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    client_id uuid,
    package_id uuid,
    credits_total integer NOT NULL,
    credits_used integer DEFAULT 0,
    credits_remaining integer NOT NULL,
    purchased_at timestamp with time zone DEFAULT now(),
    expires_at timestamp with time zone,
    payment_amount_cents integer NOT NULL,
    payment_method text,
    payment_reference text,
    CONSTRAINT credits_nonneg CHECK (((credits_total >= 0) AND (credits_used >= 0) AND (credits_remaining >= 0)))
);

-- Client progress table: tracks skill development
CREATE TABLE public.client_progress (
    email text NOT NULL,
    skills jsonb DEFAULT '{}'::jsonb NOT NULL,
    notes text,
    updated_at timestamp with time zone DEFAULT now()
);

COMMENT ON COLUMN public.client_progress.notes IS 'Instructor notes for client progress';

-- Contact messages table: stores contact form submissions
CREATE TABLE public.contact_messages (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    name text NOT NULL,
    email text NOT NULL,
    phone text,
    message text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    is_read boolean DEFAULT false
);

COMMENT ON COLUMN public.contact_messages.is_read IS 'Tracks whether admin has read this contact message';

-- SMS log table: tracks SMS messages sent
CREATE TABLE public.sms_log (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    booking_id uuid,
    client_id uuid,
    to_phone text NOT NULL,
    template text NOT NULL,
    body text NOT NULL,
    provider text,
    provider_message_id text,
    status public.msg_status DEFAULT 'pending'::public.msg_status,
    error_message text,
    sent_at timestamp with time zone DEFAULT now(),
    delivered_at timestamp with time zone
);

-- Email log table: tracks emails sent
CREATE TABLE public.email_log (
    id uuid DEFAULT extensions.uuid_generate_v4() NOT NULL,
    booking_id uuid,
    client_id uuid,
    to_email text NOT NULL,
    type text NOT NULL,
    subject text NOT NULL,
    status public.msg_status DEFAULT 'pending'::public.msg_status,
    error_message text,
    sent_at timestamp with time zone DEFAULT now(),
    opened_at timestamp with time zone
);

-- SMS queue table: queues SMS messages to be sent
CREATE TABLE public.sms_queue (
    id bigint NOT NULL,
    phone text NOT NULL,
    body text NOT NULL,
    send_after timestamp with time zone DEFAULT now() NOT NULL,
    dedupe_key text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    sent_at timestamp with time zone
);

CREATE SEQUENCE public.sms_queue_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.sms_queue_id_seq OWNED BY public.sms_queue.id;
ALTER TABLE ONLY public.sms_queue ALTER COLUMN id SET DEFAULT nextval('public.sms_queue_id_seq'::regclass);

-- Google Calendar state table: tracks sync state
CREATE TABLE public.gcal_state (
    calendar_id text NOT NULL,
    sync_token text,
    last_history_id text,
    channel_id text,
    resource_id text,
    channel_expiration timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);

-- Google Calendar sync log table: logs sync operations
CREATE TABLE public.gcal_sync_log (
    id bigint NOT NULL,
    calendar_id text NOT NULL,
    started_at timestamp with time zone DEFAULT now() NOT NULL,
    finished_at timestamp with time zone,
    status text DEFAULT 'running'::text NOT NULL,
    synced_count integer DEFAULT 0,
    inserted_count integer DEFAULT 0,
    updated_count integer DEFAULT 0,
    error_message text
);

CREATE SEQUENCE public.gcal_sync_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.gcal_sync_log_id_seq OWNED BY public.gcal_sync_log.id;
ALTER TABLE ONLY public.gcal_sync_log ALTER COLUMN id SET DEFAULT nextval('public.gcal_sync_log_id_seq'::regclass);

-- Google Calendar webhook log table: tracks webhook notifications
CREATE TABLE public.gcal_webhook_log (
    id bigint NOT NULL,
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    calendar_id text,
    channel_id text,
    resource_id text,
    message_number text,
    processed boolean DEFAULT false,
    resource_state text
);

CREATE SEQUENCE public.gcal_webhook_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.gcal_webhook_log_id_seq OWNED BY public.gcal_webhook_log.id;
ALTER TABLE ONLY public.gcal_webhook_log ALTER COLUMN id SET DEFAULT nextval('public.gcal_webhook_log_id_seq'::regclass);

-- Legacy tables (kept for backward compatibility)
CREATE TABLE public.schedule_old (
    id integer NOT NULL,
    name text DEFAULT 'Default'::text NOT NULL,
    timezone text DEFAULT 'Australia/Melbourne'::text NOT NULL
);

CREATE SEQUENCE public.schedule_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.schedule_id_seq OWNED BY public.schedule_old.id;
ALTER TABLE ONLY public.schedule_old ALTER COLUMN id SET DEFAULT nextval('public.schedule_id_seq'::regclass);

CREATE TABLE public.availability_slot_old (
    id integer NOT NULL,
    schedule_id integer,
    service_id integer,
    start_at timestamp with time zone NOT NULL,
    end_at timestamp with time zone NOT NULL,
    is_booked boolean DEFAULT false NOT NULL
);

CREATE SEQUENCE public.availability_slot_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER SEQUENCE public.availability_slot_id_seq OWNED BY public.availability_slot_old.id;
ALTER TABLE ONLY public.availability_slot_old ALTER COLUMN id SET DEFAULT nextval('public.availability_slot_id_seq'::regclass);

-- =====================================================================
-- FUNCTIONS
-- =====================================================================

-- Function: Handle new user creation (creates client record)
CREATE FUNCTION public.handle_new_user() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  -- Insert a new client record with the user's email
  INSERT INTO public.client (id, email, created_at, updated_at)
  VALUES (
    new.id,   -- Use the same UUID as auth.users for easy linking
    new.email,
    now(),
    now()
  )
  ON CONFLICT (email) DO NOTHING;  -- Skip IF email already exists
  
  RETURN new;
END;
$$;

COMMENT ON FUNCTION public.handle_new_user() IS 'Automatically creates a client record when a new user signs up via Supabase Auth';

-- Function: Check IF current user is admin
CREATE FUNCTION public.is_admin() RETURNS boolean
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO ''
    AS $$
  SELECT COALESCE(auth.jwt()->>'email', '') 
  in ('darren@automandrivingschool.com.au');
$$;

-- Function: SET updated_at timestamp
CREATE FUNCTION public.set_updated_at() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  new.updated_at = now();
  RETURN new;
END;
$$;

-- Function: SET client progress updated timestamp
CREATE FUNCTION public.set_client_progress_updated() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  new.updated_at = now();
  RETURN new;
END;
$$;

-- Function: Prevent overlapping business hours periods
CREATE FUNCTION public.prevent_business_hours_overlap() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM public.business_hours bh
        WHERE bh.day_of_week = NEW.day_of_week
          AND bh.id IS DISTINCT FROM NEW.id
          AND NEW.start_time < bh.end_time
          AND NEW.end_time > bh.start_time
    ) THEN
        RAISE EXCEPTION USING
            ERRCODE = '23514',
            MESSAGE = 'Business hours periods cannot overlap for the same day.';
    END IF;

    RETURN NEW;
END;
$$;

-- Function: UPDATE credits remaining
CREATE FUNCTION public.update_credits_remaining() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  new.credits_remaining := new.credits_total - new.credits_used;
  RETURN new;
END;
$$;

-- Function: SET booking start date
CREATE FUNCTION public.booking_set_start_date() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  new.start_date := (new.start_time at time zone 'Australia/Melbourne')::date;
  RETURN new;
END;
$$;

-- Function: SET booking start minute
CREATE FUNCTION public.booking_set_start_minute() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  new.start_minute := date_trunc('minute', new.start_time);
  RETURN new;
END;
$$;

-- Function: Calculate refund eligibility
CREATE FUNCTION public.calculate_refund_eligible(p_start_time timestamp with time zone, p_cancelled_at timestamp with time zone, p_status public.booking_status) RETURNS boolean
    LANGUAGE plpgsql IMMUTABLE STRICT
    AS $$
BEGIN
  -- Only cancelled bookings can be refund eligible
  IF p_status != 'cancelled' OR p_cancelled_at IS NULL OR p_start_time IS NULL THEN
    RETURN NULL;
  END IF;
  
  -- Cancelled 24+ hours before start_time = eligible
  RETURN (EXTRACT(EPOCH FROM (p_start_time - p_cancelled_at)) / 3600) >= 24;
END;
$$;

-- Function: UPDATE refund eligibility
CREATE FUNCTION public.update_refund_eligible() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  NEW.refund_eligible := public.calculate_refund_eligible(
    NEW.start_time,
    NEW.cancelled_at,
    NEW.status
  );
  RETURN NEW;
END;
$$;

-- Function: Mark booking as cancelled
CREATE FUNCTION public.mark_booking_cancelled(p_google_event_id text, p_cancelled_at timestamp with time zone DEFAULT NULL::timestamp with time zone) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
  UPDATE booking
  SET 
    status = 'cancelled',
    cancelled_at = COALESCE(cancelled_at, p_cancelled_at, NOW()),  -- Use provided timestamp, fallback to NOW()
    updated_at = NOW()
  WHERE google_event_id = p_google_event_id
    AND status != 'cancelled';  -- Only UPDATE IF NOT already cancelled
END;
$$;

-- Function: Mark past bookings as completed
CREATE FUNCTION public.mark_past_bookings_completed() RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
  UPDATE public.booking
  SET
    status = 'completed',
    updated_at = now()
  WHERE
    status = 'confirmed'
    AND end_time < now();  -- end_time is timestamptz, so this is safe
END;
$$;

-- Function: Map service code FROM Google Calendar event
CREATE FUNCTION public.map_service_code(p_summary text, p_minutes integer) RETURNS text
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
DECLARE
  v_code      text;
  v_is_senior boolean := false;
  v_is_manual boolean := false;
  v_is_auto   boolean := false;
  v_mins      int     := p_minutes;
  v_num       text;
BEGIN
  -- 1) Prefer explicit [code] in title, e.g. "Automatic 1h [auto_60]"
  IF p_summary ~ '\[[A-Za-z0-9_]+\]' THEN
    v_code := regexp_replace(p_summary, '.*\[(\w+)\].*', '\1');
    RETURN v_code;
  end IF;

  -- 2) Extract flags FROM keywords
  v_is_senior := p_summary ILIKE '%senior%';
  v_is_manual := p_summary ILIKE '%manual%';
  v_is_auto   := p_summary ILIKE '%automatic%' OR (NOT v_is_manual);  -- default to auto IF NOT manual

  -- 3) IF minutes NOT provided, try to parse (e.g., "1.5", "1.5h", "2 hour")
  IF v_mins is null OR v_mins <= 0 THEN
    -- get the first number like 1, 1.5, 2, 2.0
    SELECT (regexp_matches(p_summary, '(\d+(?:\.\d+)?)', 'i'))[1]
      INTO v_num;

    IF v_num is NOT null THEN
      v_mins := CEIL((v_num)::numeric * 60)::int;  -- '1.5' => 90
    end IF;
  end IF;

  -- 4) Normalize minutes INTO our SKUs
  IF v_mins BETWEEN 1 AND 70 THEN
    v_mins := 60;
  ELSIF v_mins BETWEEN 71 AND 105 THEN
    v_mins := 90;
  ELSE
    v_mins := 120;
  end IF;

  -- 5) Compose code
  IF v_is_senior AND v_is_manual THEN
    RETURN FORMAT('senior_manual_%s', v_mins);
  ELSIF v_is_senior THEN
    RETURN FORMAT('senior_auto_%s', v_mins);
  ELSIF v_is_manual THEN
    RETURN FORMAT('manual_%s', v_mins);
  ELSE
    RETURN FORMAT('auto_%s', v_mins);
  end IF;
END;
$$;

-- Function: Upsert booking FROM Google Calendar
CREATE FUNCTION public.upsert_booking_from_google(
    p_google_event_id text,
    p_calendar_id text,
    p_client_email text,
    p_first_name text,
    p_last_name text,
    p_mobile text,
    p_service_code text,
    p_price_cents integer,
    p_start timestamptz,
    p_end timestamptz,
    p_pickup text,
    p_extended jsonb,
    p_is_booking boolean,
    p_title text,
    p_client_id uuid DEFAULT NULL,  -- optional client_id
    p_is_admin_booking boolean DEFAULT false  -- optional admin booking flag
)
RETURNS TABLE(
  booking_id uuid,
  was_inserted boolean,
  sms_sent_at timestamp with time zone,
  email_confirm_sent_at timestamp with time zone
)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path TO ''
AS $$
DECLARE
  v_client_id    uuid := p_client_id;  -- Start with passed-in client_id (may be null)
  v_booking_id   uuid;
  v_was_inserted boolean;
  v_sms_sent_at  timestamptz;
  v_email_sent_at timestamptz;
  v_client_is_test boolean := false;  -- Default to false (real client)
  v_booking_is_test boolean;
  v_sms_enabled boolean;
  v_email_enabled boolean;
BEGIN
  -- Upsert client ONLY if client_id not provided AND email is available
  IF v_client_id IS NULL AND NULLIF(trim(p_client_email), '') IS NOT NULL THEN
    INSERT INTO public.client (email, first_name, last_name, mobile)
    VALUES (p_client_email, p_first_name, p_last_name, p_mobile)
    ON CONFLICT (email) DO UPDATE
      SET first_name = COALESCE(public.client.first_name, EXCLUDED.first_name),
          last_name  = COALESCE(public.client.last_name, EXCLUDED.last_name),
          mobile     = COALESCE(public.client.mobile, EXCLUDED.mobile),
          updated_at = now()
    RETURNING id INTO v_client_id;
  END IF;

  -- Fetch client's is_test status if we have a client_id
  IF v_client_id IS NOT NULL THEN
    SELECT COALESCE(is_test, false)
    INTO v_client_is_test
    FROM public.client
    WHERE id = v_client_id;
  END IF;

  -- Determine booking flags based on client test status
  -- Test client → is_test=true, notifications disabled
  -- Real client → is_test=false, notifications enabled
  v_booking_is_test := v_client_is_test;
  v_sms_enabled := NOT v_client_is_test;
  v_email_enabled := NOT v_client_is_test;

  -- Upsert booking
  INSERT INTO public.booking (
    client_id,
    google_event_id,
    google_calendar_id,
    source,
    is_booking,
    service_code,
    price_cents,
    start_time,
    end_time,
    pickup_location,
    extended,
    event_title,
    first_name,
    last_name,
    email,
    mobile,
    is_test,
    is_sms_enabled,
    is_email_enabled,
    is_admin_booking
  )
  VALUES (
    v_client_id,
    p_google_event_id,
    p_calendar_id,
    'google',
    COALESCE(p_is_booking, true),
    p_service_code,
    p_price_cents,
    p_start,
    p_end,
    p_pickup,
    COALESCE(p_extended, '{}'::jsonb),
    p_title,
    p_first_name,
    p_last_name,
    p_client_email,
    p_mobile,
    v_booking_is_test,
    v_sms_enabled,
    v_email_enabled,
    p_is_admin_booking
  )
  ON CONFLICT (google_event_id) DO UPDATE
  SET
    -- CRITICAL: Preserve existing client_id if present, only fill if missing
    client_id          = COALESCE(public.booking.client_id, EXCLUDED.client_id),
    
    google_calendar_id = EXCLUDED.google_calendar_id,
    start_time         = EXCLUDED.start_time,
    end_time           = EXCLUDED.end_time,

    -- Only fill pickup if we don't already have one
    pickup_location    = COALESCE(public.booking.pickup_location, EXCLUDED.pickup_location),

    -- Keep latest Google payload for audit/debug
    extended           = COALESCE(EXCLUDED.extended, '{}'::jsonb),

    -- Title can change in Google
    event_title        = COALESCE(EXCLUDED.event_title, public.booking.event_title),

    -- Preserve or set admin booking flag (once true, always true)
    is_admin_booking   = public.booking.is_admin_booking OR EXCLUDED.is_admin_booking,

    -- IMPORTANT: Do NOT update test/notification flags on existing bookings
    -- They are set once at creation and preserved thereafter

    updated_at         = now()
  RETURNING
  public.booking.id,
  public.booking.sms_confirm_sent_at,
  public.booking.email_confirm_sent_at,
  (xmax = 0)
  INTO
  v_booking_id,
  v_sms_sent_at,
  v_email_sent_at,
  v_was_inserted;

  -- RETURN the result with all required fields
  RETURN query
    SELECT v_booking_id, v_was_inserted, v_sms_sent_at, v_email_sent_at;
END;
$$;

-- Function: Log Google Calendar event action
CREATE FUNCTION public.log_gcal_event_action(p_sync_log_id bigint, p_calendar_id text, p_event_id text, p_booking_id bigint, p_action text, p_message text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
BEGIN
  INSERT INTO public.gcal_sync_event_log (
    sync_log_id, calendar_id, event_id, booking_id, action, message
  )
  VALUES (
    p_sync_log_id,
    p_calendar_id,
    p_event_id,
    p_booking_id,
    p_action,
    p_message
  );
END;
$$;

-- Function: Return bookable candidate start times without exposing booking or customer details.
-- Recurring availability precedence for one active instructor:
-- Service > Type > Category > General. Same-scope periods are merged.
-- Date-specific exceptions are layered from least to most specific:
-- Business-wide > Resource > Category > Type > Service (applied in that order).
-- At equal specificity, unavailable wins over available for overlapping times.
-- Recurring availability is limited to Business Hours; timed Available exceptions may open hours outside them or normally closed days.
-- Payment holds are intentionally not checked yet.
CREATE OR REPLACE FUNCTION public.get_unbooked_slot_starts(
  p_service_code text,
  p_candidate_starts timestamptz[]
)
RETURNS TABLE (start_time timestamptz)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_service_id uuid;
  v_service_type_id uuid;
  v_service_category_id uuid;
  v_resource_id uuid;
  v_resource_count integer;
  v_duration_minutes integer;
  v_buffer_minutes integer;
  v_notice_minutes integer;
  v_booking_days integer;
  v_slot_interval_minutes integer;
  v_timezone text;
BEGIN
  IF p_service_code IS NULL OR p_candidate_starts IS NULL OR cardinality(p_candidate_starts) = 0 THEN
    RETURN;
  END IF;

  IF cardinality(p_candidate_starts) > 5000 THEN
    RAISE EXCEPTION 'Too many candidate timeslots';
  END IF;

  SELECT s.id,
         s.service_type_id,
         s.service_category_id,
         s.duration_minutes
  INTO v_service_id,
       v_service_type_id,
       v_service_category_id,
       v_duration_minutes
  FROM public.service AS s
  WHERE s.code = p_service_code
    AND s.is_active IS TRUE
  LIMIT 1;

  IF v_service_id IS NULL OR v_duration_minutes IS NULL OR v_duration_minutes <= 0 THEN
    RETURN;
  END IF;

  -- Version 1 has one instructor. Do not silently assign times to the wrong
  -- resource if additional instructors are configured in the future.
  SELECT count(*), (array_agg(r.id))[1]
  INTO v_resource_count, v_resource_id
  FROM public.resource AS r
  WHERE r.is_active IS TRUE
    AND lower(r.resource_type) = 'instructor';

  IF v_resource_count <> 1 THEN
    RAISE EXCEPTION 'Booking availability requires exactly one active instructor';
  END IF;

  SELECT bs.booking_buffer_minutes,
         bs.minimum_notice_minutes,
         bs.maximum_booking_days_ahead,
         bs.default_slot_interval_minutes,
         bs.business_timezone
  INTO v_buffer_minutes,
       v_notice_minutes,
       v_booking_days,
       v_slot_interval_minutes,
       v_timezone
  FROM public.booking_settings AS bs
  LIMIT 1;

  IF NOT FOUND OR v_slot_interval_minutes IS NULL OR v_slot_interval_minutes <= 0 THEN
    RAISE EXCEPTION 'Booking settings are unavailable';
  END IF;

  RETURN QUERY
  WITH RECURSIVE applicable_rules AS (
    SELECT a.day_of_week,
           a.start_time,
           a.end_time,
           CASE a.scope
             WHEN 'service' THEN 4
             WHEN 'type' THEN 3
             WHEN 'category' THEN 2
             WHEN 'general' THEN 1
           END AS priority
    FROM public.availability AS a
    WHERE a.resource_id = v_resource_id
      AND a.is_active IS TRUE
      AND (
        a.scope = 'general'
        OR (a.scope = 'category' AND a.service_category_id = v_service_category_id)
        OR (a.scope = 'type' AND a.service_type_id = v_service_type_id)
        OR (a.scope = 'service' AND a.service_id = v_service_id)
      )
  ),
  ranked_rules AS (
    SELECT ar.*,
           max(ar.priority) OVER (PARTITION BY ar.day_of_week) AS highest_priority
    FROM applicable_rules AS ar
  ),
  permitted_periods AS (
    SELECT rr.day_of_week,
           range_agg(numrange(
             EXTRACT(EPOCH FROM rr.start_time) / 60,
             EXTRACT(EPOCH FROM rr.end_time) / 60,
             '[)'
           )) AS minutes_available
    FROM ranked_rules AS rr
    WHERE rr.priority = rr.highest_priority
    GROUP BY rr.day_of_week
  ),
  business_periods AS (
    SELECT bh.day_of_week,
           range_agg(numrange(
             EXTRACT(EPOCH FROM bh.start_time) / 60,
             EXTRACT(EPOCH FROM bh.end_time) / 60,
             '[)'
           )) AS minutes_open
    FROM public.business_hours AS bh
    GROUP BY bh.day_of_week
  ),
  proposed_dates AS (
    SELECT DISTINCT (p.start_at AT TIME ZONE v_timezone)::date AS local_date,
           EXTRACT(DOW FROM (p.start_at AT TIME ZONE v_timezone))::integer AS day_of_week
    FROM unnest(p_candidate_starts) AS p(start_at)
    WHERE p.start_at IS NOT NULL
  ),
  initial_availability AS (
    SELECT pd.local_date,
           COALESCE(pp.minutes_available, bp.minutes_open, '{}'::nummultirange)
             * COALESCE(bp.minutes_open, '{}'::nummultirange) AS minutes_available
    FROM proposed_dates AS pd
    LEFT JOIN permitted_periods AS pp ON pp.day_of_week = pd.day_of_week
    LEFT JOIN business_periods AS bp ON bp.day_of_week = pd.day_of_week
  ),
  exception_groups AS (
    SELECT e.date AS local_date,
           CASE
             WHEN e.service_id IS NOT NULL THEN 5
             WHEN e.service_type_id IS NOT NULL THEN 4
             WHEN e.service_category_id IS NOT NULL THEN 3
             WHEN e.resource_id IS NOT NULL THEN 2
             ELSE 1
           END AS priority,
           COALESCE(
             range_agg(numrange(
               COALESCE(EXTRACT(EPOCH FROM e.start_time) / 60, 0),
               COALESCE(EXTRACT(EPOCH FROM e.end_time) / 60, 1440),
               '[)'
             )) FILTER (WHERE e.is_available IS TRUE
                           AND e.start_time IS NOT NULL
                           AND e.end_time IS NOT NULL),
             '{}'::nummultirange
           ) AS added_minutes,
           COALESCE(
             range_agg(numrange(
               COALESCE(EXTRACT(EPOCH FROM e.start_time) / 60, 0),
               COALESCE(EXTRACT(EPOCH FROM e.end_time) / 60, 1440),
               '[)'
             )) FILTER (WHERE e.is_available IS FALSE),
             '{}'::nummultirange
           ) AS removed_minutes
    FROM public.availability_exceptions AS e
    JOIN proposed_dates AS pd ON pd.local_date = e.date
    WHERE e.is_active IS TRUE
      AND (e.resource_id IS NULL OR e.resource_id = v_resource_id)
      AND (e.service_type_id IS NULL OR e.service_type_id = v_service_type_id)
      AND (e.service_category_id IS NULL OR e.service_category_id = v_service_category_id)
      AND (e.service_id IS NULL OR e.service_id = v_service_id)
    GROUP BY e.date,
             CASE
               WHEN e.service_id IS NOT NULL THEN 5
               WHEN e.service_type_id IS NOT NULL THEN 4
               WHEN e.service_category_id IS NOT NULL THEN 3
               WHEN e.resource_id IS NOT NULL THEN 2
               ELSE 1
             END
  ),
  exception_layers AS (
    SELECT eg.*,
           row_number() OVER (PARTITION BY eg.local_date ORDER BY eg.priority) AS layer_number
    FROM exception_groups AS eg
  ),
  resolved_availability AS (
    SELECT ia.local_date,
           0::bigint AS layer_number,
           ia.minutes_available
    FROM initial_availability AS ia

    UNION ALL

    SELECT ra.local_date,
           el.layer_number,
           (ra.minutes_available + el.added_minutes) - el.removed_minutes
    FROM resolved_availability AS ra
    JOIN exception_layers AS el
      ON el.local_date = ra.local_date
     AND el.layer_number = ra.layer_number + 1
  ),
  final_availability AS (
    SELECT DISTINCT ON (ra.local_date)
           ra.local_date,
           ra.minutes_available
    FROM resolved_availability AS ra
    ORDER BY ra.local_date, ra.layer_number DESC
  )
  SELECT DISTINCT proposed.start_at
  FROM unnest(p_candidate_starts) AS proposed(start_at)
  WHERE proposed.start_at IS NOT NULL
    AND proposed.start_at >= now() + make_interval(mins => v_notice_minutes)
    AND (proposed.start_at AT TIME ZONE v_timezone)::date
      BETWEEN (now() AT TIME ZONE v_timezone)::date
          AND (now() AT TIME ZONE v_timezone)::date + v_booking_days
    -- Candidate starts may follow the normal Business Hours grid or the grid
    -- anchored to a timed Available Exception. The final availability check below
    -- still validates the entire service duration and exception precedence.
    AND (
      EXISTS (
        SELECT 1
        FROM public.business_hours AS bh
        WHERE bh.day_of_week = EXTRACT(DOW FROM (proposed.start_at AT TIME ZONE v_timezone))::integer
          AND (proposed.start_at AT TIME ZONE v_timezone)::time >= bh.start_time
          AND (proposed.start_at AT TIME ZONE v_timezone)::time < bh.end_time
          AND MOD(
            EXTRACT(EPOCH FROM (
              (proposed.start_at AT TIME ZONE v_timezone)::time - bh.start_time
            ))::integer,
            v_slot_interval_minutes * 60
          ) = 0
      )
      OR EXISTS (
        SELECT 1
        FROM public.availability_exceptions AS e
        WHERE e.date = (proposed.start_at AT TIME ZONE v_timezone)::date
          AND e.is_active IS TRUE
          AND e.is_available IS TRUE
          AND e.start_time IS NOT NULL
          AND e.end_time IS NOT NULL
          AND (e.resource_id IS NULL OR e.resource_id = v_resource_id)
          AND (e.service_type_id IS NULL OR e.service_type_id = v_service_type_id)
          AND (e.service_category_id IS NULL OR e.service_category_id = v_service_category_id)
          AND (e.service_id IS NULL OR e.service_id = v_service_id)
          AND (proposed.start_at AT TIME ZONE v_timezone)::time >= e.start_time
          AND (proposed.start_at AT TIME ZONE v_timezone)::time < e.end_time
          AND MOD(
            EXTRACT(EPOCH FROM (
              (proposed.start_at AT TIME ZONE v_timezone)::time - e.start_time
            ))::integer,
            v_slot_interval_minutes * 60
          ) = 0
      )
    )
    AND EXISTS (
      SELECT 1
      FROM final_availability AS fa
      WHERE fa.local_date = (proposed.start_at AT TIME ZONE v_timezone)::date
        AND fa.minutes_available @> numrange(
          EXTRACT(EPOCH FROM (proposed.start_at AT TIME ZONE v_timezone)::time) / 60,
          EXTRACT(EPOCH FROM (proposed.start_at AT TIME ZONE v_timezone)::time) / 60 + v_duration_minutes,
          '[)'
        )
    )
    AND NOT EXISTS (
      SELECT 1
      FROM public.booking AS b
      WHERE b.status = 'confirmed'::public.booking_status
        AND b.is_deleted IS NOT TRUE
        AND b.start_time < proposed.start_at + make_interval(mins => v_duration_minutes + v_buffer_minutes)
        AND b.end_time + make_interval(mins => v_buffer_minutes) > proposed.start_at
    )
  ORDER BY proposed.start_at;
END;
$$;

-- Preserve explicit access: public callers receive only permitted timestamps.

-- =====================================================================
-- TRIGGERS
-- =====================================================================

-- Trigger: Auto-create client on new auth user
CREATE TRIGGER on_auth_user_created 
    AFTER INSERT ON auth.users 
    FOR EACH ROW 
    EXECUTE FUNCTION public.handle_new_user();

-- Trigger: UPDATE timestamp on client changes
CREATE TRIGGER t_client_updated 
    BEFORE UPDATE ON public.client 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on booking changes
CREATE TRIGGER t_booking_updated 
    BEFORE UPDATE ON public.booking 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on client progress changes
CREATE TRIGGER t_client_progress_updated 
    BEFORE UPDATE ON public.client_progress 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_client_progress_updated();

-- Trigger: UPDATE timestamp on service category changes
CREATE TRIGGER t_service_category_updated 
    BEFORE UPDATE ON public.service_category 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on service type changes
CREATE TRIGGER t_service_type_updated 
    BEFORE UPDATE ON public.service_type 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on resource changes
CREATE TRIGGER t_resource_updated 
    BEFORE UPDATE ON public.resource 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on availability changes
CREATE TRIGGER t_availability_updated 
    BEFORE UPDATE ON public.availability 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on availability exceptions changes
CREATE TRIGGER t_availability_exceptions_updated 
    BEFORE UPDATE ON public.availability_exceptions 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE remaining credits on client_credit changes
CREATE TRIGGER t_client_credit_remaining 
    BEFORE INSERT OR UPDATE ON public.client_credit 
    FOR EACH ROW 
    EXECUTE FUNCTION public.update_credits_remaining();

-- Trigger: SET booking start date
CREATE TRIGGER trg_booking_set_start_date 
    BEFORE INSERT OR UPDATE OF start_time ON public.booking 
    FOR EACH ROW 
    EXECUTE FUNCTION public.booking_set_start_date();

-- Trigger: SET booking start minute
CREATE TRIGGER trg_booking_set_start_minute 
    BEFORE INSERT OR UPDATE OF start_time ON public.booking 
    FOR EACH ROW 
    EXECUTE FUNCTION public.booking_set_start_minute();

-- Trigger: UPDATE refund eligibility
CREATE TRIGGER trigger_update_refund_eligible 
    BEFORE INSERT OR UPDATE OF start_time, cancelled_at, status ON public.booking 
    FOR EACH ROW 
    EXECUTE FUNCTION public.update_refund_eligible();

-- Trigger: Prevent overlapping business hours
CREATE TRIGGER trg_business_hours_prevent_overlap 
    BEFORE INSERT OR UPDATE ON public.business_hours 
    FOR EACH ROW 
    EXECUTE FUNCTION public.prevent_business_hours_overlap();

-- Trigger: UPDATE timestamp on business hours changes
CREATE TRIGGER t_business_hours_updated 
    BEFORE UPDATE ON public.business_hours 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- Trigger: UPDATE timestamp on booking settings changes
CREATE TRIGGER t_booking_settings_updated 
    BEFORE UPDATE ON public.booking_settings 
    FOR EACH ROW 
    EXECUTE FUNCTION public.set_updated_at();

-- =====================================================================
-- PRIMARY KEYS
-- =====================================================================

ALTER TABLE ONLY public.client
    ADD CONSTRAINT client_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.client
    ADD CONSTRAINT client_email_key UNIQUE (email);

ALTER TABLE ONLY public.service_category
    ADD CONSTRAINT service_category_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.service_category
    ADD CONSTRAINT service_category_name_key UNIQUE (name);

ALTER TABLE ONLY public.service_type
    ADD CONSTRAINT service_type_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.service
    ADD CONSTRAINT service_pkey1 PRIMARY KEY (id);

ALTER TABLE ONLY public.service
    ADD CONSTRAINT service_code_key UNIQUE (code);

ALTER TABLE ONLY public.business_hours
    ADD CONSTRAINT business_hours_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.business_hours
    ADD CONSTRAINT business_hours_exact_period_key UNIQUE (day_of_week, start_time, end_time);

ALTER TABLE ONLY public.booking_settings
    ADD CONSTRAINT booking_settings_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.resource
    ADD CONSTRAINT resource_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.availability
    ADD CONSTRAINT availability_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.availability_exceptions
    ADD CONSTRAINT availability_exceptions_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.package
    ADD CONSTRAINT package_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.package
    ADD CONSTRAINT package_name_key UNIQUE (name);

ALTER TABLE ONLY public.booking
    ADD CONSTRAINT booking_pkey1 PRIMARY KEY (id);

ALTER TABLE ONLY public.booking
    ADD CONSTRAINT booking_google_event_id_key UNIQUE (google_event_id);

ALTER TABLE ONLY public.client_credit
    ADD CONSTRAINT client_credit_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.client_progress
    ADD CONSTRAINT client_progress_pkey PRIMARY KEY (email);

ALTER TABLE ONLY public.contact_messages
    ADD CONSTRAINT contact_messages_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.sms_log
    ADD CONSTRAINT sms_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.email_log
    ADD CONSTRAINT email_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.sms_queue
    ADD CONSTRAINT sms_queue_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.gcal_state
    ADD CONSTRAINT gcal_state_pkey PRIMARY KEY (calendar_id);

ALTER TABLE ONLY public.gcal_sync_log
    ADD CONSTRAINT gcal_sync_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.gcal_webhook_log
    ADD CONSTRAINT gcal_webhook_log_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.schedule_old
    ADD CONSTRAINT schedule_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.availability_slot_old
    ADD CONSTRAINT availability_slot_pkey PRIMARY KEY (id);

-- =====================================================================
-- INDEXES
-- =====================================================================

-- Client indexes
CREATE INDEX idx_client_email ON public.client USING btree (email);
CREATE INDEX idx_client_intake_completed ON public.client USING btree (intake_completed) WHERE (intake_completed = false);
CREATE INDEX idx_client_is_test ON public.client USING btree (is_test);
CREATE INDEX idx_client_stripe_customer_id ON public.client USING btree (stripe_customer_id) WHERE (stripe_customer_id IS NOT NULL);

-- Service category indexes
CREATE INDEX idx_service_category_sort_order ON public.service_category USING btree (sort_order);
CREATE INDEX idx_service_category_is_active ON public.service_category USING btree (is_active);

-- Service type indexes
CREATE UNIQUE INDEX service_type_name_unique ON public.service_type USING btree (lower(name));

-- Service indexes
CREATE INDEX idx_service_sort_order ON public.service USING btree (sort_order);
CREATE INDEX idx_service_category_id ON public.service USING btree (service_category_id);
CREATE INDEX idx_service_service_type ON public.service USING btree (service_type_id);

-- Availability indexes
CREATE INDEX idx_availability_resource_day_active ON public.availability USING btree (resource_id, day_of_week) WHERE (is_active = true);
CREATE INDEX idx_availability_type_day_active ON public.availability USING btree (service_type_id, day_of_week) WHERE ((is_active = true) AND (service_type_id IS NOT NULL));
CREATE INDEX idx_availability_category_day_active ON public.availability USING btree (service_category_id, day_of_week) WHERE ((is_active = true) AND (service_category_id IS NOT NULL));
CREATE INDEX idx_availability_service_day_active ON public.availability USING btree (service_id, day_of_week) WHERE ((is_active = true) AND (service_id IS NOT NULL));

-- Availability exceptions indexes
CREATE INDEX idx_availability_exceptions_date_active ON public.availability_exceptions USING btree (date) WHERE (is_active = true);
CREATE INDEX idx_availability_exceptions_resource_date_active ON public.availability_exceptions USING btree (resource_id, date) WHERE ((is_active = true) AND (resource_id IS NOT NULL));
CREATE INDEX idx_availability_exceptions_type_date_active ON public.availability_exceptions USING btree (service_type_id, date) WHERE ((is_active = true) AND (service_type_id IS NOT NULL));
CREATE INDEX idx_availability_exceptions_category_date_active ON public.availability_exceptions USING btree (service_category_id, date) WHERE ((is_active = true) AND (service_category_id IS NOT NULL));
CREATE INDEX idx_availability_exceptions_service_date_active ON public.availability_exceptions USING btree (service_id, date) WHERE ((is_active = true) AND (service_id IS NOT NULL));

-- Business Hours indexes
CREATE INDEX idx_business_hours_day_start ON public.business_hours USING btree (day_of_week, start_time);

-- Booking Settings indexes
CREATE UNIQUE INDEX booking_settings_single_row_idx ON public.booking_settings ((true));

-- Booking indexes
CREATE INDEX idx_booking_client_id ON public.booking USING btree (client_id);
CREATE INDEX idx_booking_email ON public.booking USING btree (email);
CREATE INDEX idx_booking_google_event_id ON public.booking USING btree (google_event_id);
CREATE INDEX idx_booking_start_time ON public.booking USING btree (start_time);
CREATE INDEX idx_booking_end_time ON public.booking USING btree (end_time);
CREATE INDEX idx_booking_start_date ON public.booking USING btree (start_date);
CREATE INDEX idx_booking_status ON public.booking USING btree (status);
CREATE INDEX idx_booking_upcoming ON public.booking USING btree (start_time) WHERE (status = 'confirmed'::public.booking_status);
CREATE INDEX idx_booking_email_confirm ON public.booking USING btree (email_confirm_sent_at) WHERE (email_confirm_sent_at IS NOT NULL);
CREATE INDEX idx_booking_refunded ON public.booking USING btree (refunded) WHERE (refunded = true);
CREATE INDEX idx_booking_refund_eligible ON public.booking USING btree (refund_eligible) WHERE (status = 'cancelled'::public.booking_status);
CREATE INDEX idx_booking_validation_pending ON public.booking USING btree (validation_checked_at) WHERE ((validation_checked_at IS NULL) OR (is_mobile_valid IS NULL) OR (is_pickup_location_valid IS NULL));
CREATE INDEX booking_reminder_scan_idx ON public.booking USING btree (start_time) WHERE ((is_booking IS TRUE) AND ((status IS NULL) OR (status = 'confirmed'::public.booking_status)) AND (sms_reminder_sent_at IS NULL));
CREATE INDEX idx_booking_is_test ON public.booking USING btree (is_test);
CREATE INDEX idx_booking_stripe_checkout_session_id ON public.booking USING btree (stripe_checkout_session_id) WHERE (stripe_checkout_session_id IS NOT NULL);
CREATE INDEX idx_booking_stripe_payment_intent_id ON public.booking USING btree (stripe_payment_intent_id) WHERE (stripe_payment_intent_id IS NOT NULL);
CREATE INDEX idx_booking_unpaid_confirmed ON public.booking USING btree (client_id, is_paid, status, is_test) WHERE ((is_paid = false) AND (status = 'confirmed'::public.booking_status) AND (is_test = false));

-- Unique constraint indexes
CREATE UNIQUE INDEX ux_booking_client_start_min ON public.booking USING btree (client_id, start_minute) WHERE ((source = 'portal'::text) AND (is_deleted = false));

-- Contact messages indexes
CREATE INDEX idx_contact_messages_created ON public.contact_messages USING btree (created_at DESC);
CREATE INDEX idx_contact_messages_is_read ON public.contact_messages USING btree (is_read);

-- SMS/Email log indexes
CREATE INDEX idx_sms_booking ON public.sms_log USING btree (booking_id);
CREATE INDEX idx_email_booking ON public.email_log USING btree (booking_id);
CREATE UNIQUE INDEX ux_sms_once_per_type ON public.sms_log USING btree (booking_id, template) WHERE (status = ANY (ARRAY['pending'::public.msg_status, 'sent'::public.msg_status, 'delivered'::public.msg_status]));
CREATE UNIQUE INDEX ux_email_once_per_type ON public.email_log USING btree (booking_id, type) WHERE (status = ANY (ARRAY['pending'::public.msg_status, 'sent'::public.msg_status, 'delivered'::public.msg_status]));

-- SMS queue indexes
CREATE UNIQUE INDEX sms_queue_dedupe_idx ON public.sms_queue USING btree (dedupe_key);

-- Google Calendar indexes
CREATE UNIQUE INDEX gcal_webhook_log_dedupe ON public.gcal_webhook_log USING btree (channel_id, message_number) WHERE (message_number IS NOT NULL);

-- =====================================================================
-- FOREIGN KEYS
-- =====================================================================

ALTER TABLE ONLY public.booking
    ADD CONSTRAINT booking_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.client(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.booking
    ADD CONSTRAINT booking_service_code_fkey FOREIGN KEY (service_code) REFERENCES public.service(code) ON DELETE RESTRICT;

ALTER TABLE ONLY public.client_credit
    ADD CONSTRAINT client_credit_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.client(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.client_credit
    ADD CONSTRAINT client_credit_package_id_fkey FOREIGN KEY (package_id) REFERENCES public.package(id);

ALTER TABLE ONLY public.service
    ADD CONSTRAINT service_category_id_fkey FOREIGN KEY (service_category_id) REFERENCES public.service_category(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.service
    ADD CONSTRAINT service_service_type_fkey FOREIGN KEY (service_type_id) REFERENCES public.service_type(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.availability
    ADD CONSTRAINT availability_resource_fkey FOREIGN KEY (resource_id) REFERENCES public.resource(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.availability
    ADD CONSTRAINT availability_service_type_fkey FOREIGN KEY (service_type_id) REFERENCES public.service_type(id);

ALTER TABLE ONLY public.availability
    ADD CONSTRAINT availability_service_category_fkey FOREIGN KEY (service_category_id) REFERENCES public.service_category(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.availability
    ADD CONSTRAINT availability_service_fkey FOREIGN KEY (service_id) REFERENCES public.service(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.availability_exceptions
    ADD CONSTRAINT availability_exceptions_resource_fkey FOREIGN KEY (resource_id) REFERENCES public.resource(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.availability_exceptions
    ADD CONSTRAINT availability_exceptions_service_type_fkey FOREIGN KEY (service_type_id) REFERENCES public.service_type(id);

ALTER TABLE ONLY public.availability_exceptions
    ADD CONSTRAINT availability_exceptions_service_category_fkey FOREIGN KEY (service_category_id) REFERENCES public.service_category(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.availability_exceptions
    ADD CONSTRAINT availability_exceptions_service_fkey FOREIGN KEY (service_id) REFERENCES public.service(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.sms_log
    ADD CONSTRAINT sms_log_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.booking(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.sms_log
    ADD CONSTRAINT sms_log_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.client(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.email_log
    ADD CONSTRAINT email_log_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.booking(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.email_log
    ADD CONSTRAINT email_log_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.client(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.availability_slot_old
    ADD CONSTRAINT availability_slot_schedule_id_fkey FOREIGN KEY (schedule_id) REFERENCES public.schedule_old(id) ON DELETE CASCADE;

-- =====================================================================
-- ROW LEVEL SECURITY (RLS)
-- =====================================================================

ALTER TABLE public.client ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_category ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service_type ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.service ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.resource ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.availability ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.availability_exceptions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_hours ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.package ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.client_credit ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.client_progress ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contact_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sms_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.email_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sms_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gcal_state ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gcal_sync_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gcal_webhook_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.availability_slot_old ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.schedule_old ENABLE ROW LEVEL SECURITY;

-- =====================================================================
-- RLS POLICIES
-- =====================================================================

-- Client policies
CREATE POLICY client_select ON public.client FOR SELECT TO authenticated 
    USING (public.is_admin() OR (email = COALESCE(( SELECT (auth.jwt() ->> 'email'::text) AS text), ''::text)));

CREATE POLICY client_insert ON public.client FOR INSERT TO authenticated, anon 
    WITH CHECK (((( SELECT auth.role() AS role) = 'service_role'::text) OR public.is_admin() OR (email = COALESCE(( SELECT (auth.jwt() ->> 'email'::text)), ''::text))));

CREATE POLICY client_update ON public.client FOR UPDATE TO authenticated 
    USING ((public.is_admin() OR (email = COALESCE((auth.jwt() ->> 'email'::text), ''::text)))) 
    WITH CHECK ((public.is_admin() OR (email = COALESCE((auth.jwt() ->> 'email'::text), ''::text))));

-- Service category policies
CREATE POLICY "Users can read active service categories" ON public.service_category FOR SELECT TO authenticated, anon 
    USING ((is_active = true));

CREATE POLICY "Admin can insert service categories" ON public.service_category FOR INSERT TO authenticated
    WITH CHECK (public.is_admin());

CREATE POLICY "Admin can update service categories" ON public.service_category FOR UPDATE TO authenticated
    USING (public.is_admin())
    WITH CHECK (public.is_admin());

CREATE POLICY "Admin can delete service categories" ON public.service_category FOR DELETE TO authenticated
    USING (public.is_admin());

CREATE POLICY "Service role full access service_category" ON public.service_category TO service_role 
    USING (true);

-- Service type policies
CREATE POLICY "Users can read service types" ON public.service_type FOR SELECT TO anon, authenticated 
    USING ((is_active = true) OR public.is_admin());

CREATE POLICY "Service role full access service_type" ON public.service_type TO service_role 
    USING (true) 
    WITH CHECK (true);

-- Service policies
CREATE POLICY "Users can read active services" ON public.service FOR SELECT TO authenticated, anon 
    USING ((is_active = true));

CREATE POLICY "Service role full access service" ON public.service TO service_role 
    USING (true);

-- Resource policies
CREATE POLICY "Users can read active resources" ON public.resource FOR SELECT TO anon, authenticated 
    USING ((is_active = true) OR public.is_admin());

CREATE POLICY "Service role full access resource" ON public.resource TO service_role 
    USING (true) 
    WITH CHECK (true);

-- Availability policies
CREATE POLICY "Users can read active availability" ON public.availability FOR SELECT TO anon, authenticated 
    USING ((is_active = true) OR public.is_admin());

CREATE POLICY "Admins can insert availability" ON public.availability FOR INSERT TO authenticated 
    WITH CHECK (public.is_admin());

CREATE POLICY "Admins can update availability" ON public.availability FOR UPDATE TO authenticated 
    USING (public.is_admin()) 
    WITH CHECK (public.is_admin());

CREATE POLICY "Admins can delete availability" ON public.availability FOR DELETE TO authenticated 
    USING (public.is_admin());

CREATE POLICY "Service role full access availability" ON public.availability TO service_role 
    USING (true) 
    WITH CHECK (true);

-- Availability exceptions policies
CREATE POLICY "Users can read active availability exceptions" ON public.availability_exceptions FOR SELECT TO anon, authenticated 
    USING ((is_active = true) OR public.is_admin());

CREATE POLICY "Admins can insert availability exceptions" ON public.availability_exceptions FOR INSERT TO authenticated 
    WITH CHECK (public.is_admin());

CREATE POLICY "Admins can update availability exceptions" ON public.availability_exceptions FOR UPDATE TO authenticated 
    USING (public.is_admin()) 
    WITH CHECK (public.is_admin());

CREATE POLICY "Admins can delete availability exceptions" ON public.availability_exceptions FOR DELETE TO authenticated 
    USING (public.is_admin());

CREATE POLICY "Service role full access availability_exceptions" ON public.availability_exceptions TO service_role 
    USING (true) 
    WITH CHECK (true);

-- Business Hours policies
CREATE POLICY "Users can read business hours" ON public.business_hours FOR SELECT TO anon, authenticated 
    USING (true);

CREATE POLICY "Admins can insert business hours" ON public.business_hours FOR INSERT TO authenticated 
    WITH CHECK (public.is_admin());

CREATE POLICY "Admins can update business hours" ON public.business_hours FOR UPDATE TO authenticated 
    USING (public.is_admin()) 
    WITH CHECK (public.is_admin());

CREATE POLICY "Admins can delete business hours" ON public.business_hours FOR DELETE TO authenticated 
    USING (public.is_admin());

CREATE POLICY "Service role full access business_hours" ON public.business_hours TO service_role 
    USING (true) 
    WITH CHECK (true);

-- Booking Settings policies
CREATE POLICY "Users can read booking settings" ON public.booking_settings FOR SELECT TO anon, authenticated 
    USING (true);

CREATE POLICY "Admins can update booking settings" ON public.booking_settings FOR UPDATE TO authenticated 
    USING (public.is_admin()) 
    WITH CHECK (public.is_admin());

CREATE POLICY "Service role full access booking_settings" ON public.booking_settings TO service_role 
    USING (true) 
    WITH CHECK (true);

-- Package policies
CREATE POLICY "Users can read active packages" ON public.package FOR SELECT TO authenticated, anon 
    USING ((is_active = true));

CREATE POLICY "Service role full access package" ON public.package TO service_role 
    USING (true);

-- Booking policies
CREATE POLICY booking_select ON public.booking FOR SELECT TO authenticated 
    USING ((public.is_admin() OR (client_id IN ( SELECT client.id FROM public.client WHERE (client.email = COALESCE(( SELECT (auth.jwt() ->> 'email'::text)), ''::text))))));

CREATE POLICY booking_admin_mutate ON public.booking FOR ALL TO authenticated, anon 
    USING (((( SELECT auth.role() AS role) = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((( SELECT auth.role() AS role) = 'service_role'::text) OR public.is_admin()));

CREATE POLICY booking_client_update_contact ON public.booking FOR UPDATE TO authenticated 
    USING ((client_id IN ( SELECT client.id FROM public.client WHERE (client.email = COALESCE((auth.jwt() ->> 'email'::text), ''::text))))) 
    WITH CHECK ((client_id IN ( SELECT client.id FROM public.client WHERE (client.email = COALESCE((auth.jwt() ->> 'email'::text), ''::text)))));

COMMENT ON POLICY booking_client_update_contact ON public.booking IS 'Allows authenticated clients to update mobile, pickup_location, and validation fields on their own confirmed bookings';

-- Client credit policies
CREATE POLICY "Users can read own credits" ON public.client_credit FOR SELECT TO authenticated 
    USING ((client_id IN ( SELECT client.id FROM public.client WHERE (client.email = (auth.jwt() ->> 'email'::text)))));

CREATE POLICY "Service role full access client_credit" ON public.client_credit TO service_role 
    USING (true);

-- Client progress policies
CREATE POLICY client_progress_all ON public.client_progress TO authenticated, anon 
    USING (((auth.role() = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((auth.role() = 'service_role'::text) OR public.is_admin()));

CREATE POLICY "Service role full access client_progress" ON public.client_progress TO service_role 
    USING (true);

-- Contact messages policies
CREATE POLICY "Allow public to insert contact messages" ON public.contact_messages FOR INSERT TO authenticated, anon 
    WITH CHECK (true);

CREATE POLICY "Anon can insert messages" ON public.contact_messages FOR INSERT TO authenticated, anon 
    WITH CHECK (true);

CREATE POLICY contact_messages_insert ON public.contact_messages FOR INSERT TO authenticated, anon 
    WITH CHECK (true);

CREATE POLICY "Users can read own messages" ON public.contact_messages FOR SELECT TO authenticated 
    USING (((auth.jwt() ->> 'email'::text) = email));

CREATE POLICY contact_messages_select ON public.contact_messages FOR SELECT TO authenticated 
    USING (public.is_admin());

CREATE POLICY "Allow admin to read contact messages" ON public.contact_messages FOR SELECT TO authenticated 
    USING ((EXISTS ( SELECT 1 FROM public.client WHERE ((client.id = auth.uid()) AND (client.is_admin = true)))));

CREATE POLICY "Allow authenticated to UPDATE contact messages" ON public.contact_messages FOR UPDATE TO authenticated 
    USING (true) WITH CHECK (true);

CREATE POLICY "Service role full access contact_messages" ON public.contact_messages TO service_role 
    USING (true);

-- SMS log policies
CREATE POLICY sms_log_read_read ON public.sms_log FOR SELECT TO authenticated 
    USING (public.is_admin());

CREATE POLICY sms_log_write_write ON public.sms_log TO authenticated, anon 
    USING (((auth.role() = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((auth.role() = 'service_role'::text) OR public.is_admin()));

CREATE POLICY "Service role full access sms_log" ON public.sms_log TO service_role 
    USING (true);

-- Email log policies
CREATE POLICY email_log_read_read ON public.email_log FOR SELECT TO authenticated 
    USING (public.is_admin());

CREATE POLICY email_log_write_write ON public.email_log TO authenticated, anon 
    USING (((auth.role() = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((auth.role() = 'service_role'::text) OR public.is_admin()));

CREATE POLICY "Service role full access email_log" ON public.email_log TO service_role 
    USING (true);

-- SMS queue policies
CREATE POLICY "Service role full access sms_queue" ON public.sms_queue TO service_role 
    USING (true);

-- Google Calendar state policies
CREATE POLICY gcal_state_read_read ON public.gcal_state FOR SELECT TO authenticated 
    USING (public.is_admin());

CREATE POLICY gcal_state_write_write ON public.gcal_state TO authenticated, anon 
    USING (((auth.role() = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((auth.role() = 'service_role'::text) OR public.is_admin()));

CREATE POLICY "Service role full access gcal_state" ON public.gcal_state TO service_role 
    USING (true);

-- Google Calendar sync log policies
CREATE POLICY gcal_sync_log_read_read ON public.gcal_sync_log FOR SELECT TO authenticated 
    USING (public.is_admin());

CREATE POLICY gcal_sync_log_write_write ON public.gcal_sync_log TO authenticated, anon 
    USING (((auth.role() = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((auth.role() = 'service_role'::text) OR public.is_admin()));

CREATE POLICY "Service role full access gcal_sync_log" ON public.gcal_sync_log TO service_role 
    USING (true);

-- Google Calendar webhook log policies
CREATE POLICY gcal_webhook_log_read_read ON public.gcal_webhook_log FOR SELECT TO authenticated 
    USING (public.is_admin());

CREATE POLICY gcal_webhook_log_write_write ON public.gcal_webhook_log TO authenticated, anon 
    USING (((auth.role() = 'service_role'::text) OR public.is_admin())) 
    WITH CHECK (((auth.role() = 'service_role'::text) OR public.is_admin()));

CREATE POLICY "Service role full access gcal_webhook_log" ON public.gcal_webhook_log TO service_role 
    USING (true);

-- Legacy table policies
CREATE POLICY schedule_select_public ON public.schedule_old FOR SELECT 
    USING (true);

CREATE POLICY slot_select_free ON public.availability_slot_old FOR SELECT 
    USING ((is_booked = false));

-- =====================================================================
-- EXPLICIT API GRANTS
-- =====================================================================

GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

-- Booking timeslot function grants (restrict default PUBLIC access)
REVOKE ALL ON FUNCTION public.get_unbooked_slot_starts(text, timestamptz[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_unbooked_slot_starts(text, timestamptz[]) TO anon, authenticated;

-- Service table grants
GRANT SELECT ON TABLE public.service TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.service TO authenticated;

-- Service category table grants
GRANT SELECT ON TABLE public.service_category TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.service_category TO authenticated;

-- Service type table grants
GRANT SELECT ON TABLE public.service_type TO anon, authenticated;
GRANT ALL PRIVILEGES ON TABLE public.service_type TO service_role;

-- Resource table grants
GRANT SELECT ON TABLE public.resource TO anon, authenticated;
GRANT ALL PRIVILEGES ON TABLE public.resource TO service_role;

-- Availability table grants
GRANT SELECT ON TABLE public.availability TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.availability TO authenticated;
GRANT ALL PRIVILEGES ON TABLE public.availability TO service_role;

-- Availability exceptions table grants
GRANT SELECT ON TABLE public.availability_exceptions TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.availability_exceptions TO authenticated;
GRANT ALL PRIVILEGES ON TABLE public.availability_exceptions TO service_role;

-- Business Hours table grants
GRANT SELECT ON TABLE public.business_hours TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.business_hours TO authenticated;
GRANT ALL PRIVILEGES ON TABLE public.business_hours TO service_role;

-- Booking Settings table grants
GRANT SELECT ON TABLE public.booking_settings TO anon;
GRANT SELECT, UPDATE ON TABLE public.booking_settings TO authenticated;
GRANT ALL PRIVILEGES ON TABLE public.booking_settings TO service_role;

-- Create the initial singleton booking settings record.
INSERT INTO public.booking_settings (
    business_timezone,
    minimum_notice_minutes,
    maximum_booking_days_ahead,
    booking_buffer_minutes,
    payment_hold_minutes,
    default_slot_interval_minutes,
    cancellation_cutoff_minutes
)
SELECT
    'Australia/Melbourne',
    240,
    60,
    15,
    15,
    15,
    1440
WHERE NOT EXISTS (
    SELECT 1
    FROM public.booking_settings
);

-- Create the initial resource: Darren (instructor)
INSERT INTO public.resource (
    name,
    resource_type,
    email,
    is_active
)
SELECT
    'Darren',
    'instructor',
    'darren@automandrivingschool.com.au',
    true
WHERE NOT EXISTS (
    SELECT 1
    FROM public.resource
    WHERE lower(name) = lower('Darren')
      AND resource_type = 'instructor'
);

-- Create initial service types
INSERT INTO public.service_type (
    name,
    sort_order,
    is_active
)
SELECT
    'Automatic',
    1,
    true
WHERE NOT EXISTS (
    SELECT 1
    FROM public.service_type
    WHERE lower(name) = 'automatic'
);

INSERT INTO public.service_type (
    name,
    sort_order,
    is_active
)
SELECT
    'Manual',
    2,
    true
WHERE NOT EXISTS (
    SELECT 1
    FROM public.service_type
    WHERE lower(name) = 'manual'
);

-- Map existing Auto-Man services to service types
UPDATE public.service s
SET service_type_id = st.id
FROM public.service_type st
WHERE lower(st.name) = 'automatic'
  AND s.code IN (
      'auto_60',
      'auto_90',
      'auto_120',
      'senior_auto_60'
  )
  AND s.service_type_id IS NULL;

UPDATE public.service s
SET service_type_id = st.id
FROM public.service_type st
WHERE lower(st.name) = 'manual'
  AND s.code IN (
      'manual_60',
      'manual_90',
      'manual_120',
      'senior_manual_60'
  )
  AND s.service_type_id IS NULL;

-- =====================================================================
-- SUPABASE STORAGE: SERVICE CATEGORY ICONS
-- =====================================================================

-- Public bucket for service category icon images
INSERT INTO storage.buckets (
    id,
    name,
    public,
    file_size_limit,
    allowed_mime_types
)
VALUES (
    'service-category-icons',
    'service-category-icons',
    true,
    2097152,
    ARRAY['image/png', 'image/jpeg', 'image/webp']
)
ON CONFLICT (id) DO UPDATE
SET
    name = EXCLUDED.name,
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "Public can view service category icons" ON storage.objects;
DROP POLICY IF EXISTS "Admins can upload service category icons" ON storage.objects;
DROP POLICY IF EXISTS "Admins can update service category icons" ON storage.objects;
DROP POLICY IF EXISTS "Admins can delete service category icons" ON storage.objects;

CREATE POLICY "Public can view service category icons"
ON storage.objects
FOR SELECT
TO public
USING (
    bucket_id = 'service-category-icons'
);

CREATE POLICY "Admins can upload service category icons"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
    bucket_id = 'service-category-icons'
    AND public.is_admin()
);

CREATE POLICY "Admins can update service category icons"
ON storage.objects
FOR UPDATE
TO authenticated
USING (
    bucket_id = 'service-category-icons'
    AND public.is_admin()
)
WITH CHECK (
    bucket_id = 'service-category-icons'
    AND public.is_admin()
);

CREATE POLICY "Admins can delete service category icons"
ON storage.objects
FOR DELETE
TO authenticated
USING (
    bucket_id = 'service-category-icons'
    AND public.is_admin()
);

-- =====================================================================
-- END OF SCHEMA
-- =====================================================================

