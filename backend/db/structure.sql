SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: make_append_only(regclass); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.make_append_only(target regclass) RETURNS void
    LANGUAGE plpgsql
    AS $$
BEGIN
  EXECUTE format('CREATE TRIGGER append_only_rows BEFORE UPDATE OR DELETE ON %s FOR EACH ROW EXECUTE FUNCTION refuse_change()', target);
  EXECUTE format('CREATE TRIGGER append_only_table BEFORE TRUNCATE ON %s FOR EACH STATEMENT EXECUTE FUNCTION refuse_change()', target);
END
$$;


--
-- Name: refuse_back_dated_pay(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.refuse_back_dated_pay() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM salary_histories s WHERE s.employee_id = NEW.employee_id AND s.added_on > NEW.added_on) THEN
    RAISE EXCEPTION 'a salary line can''t be dated before the employee''s latest line';
  END IF;
  RETURN NEW;
END
$$;


--
-- Name: refuse_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.refuse_change() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  RAISE EXCEPTION '% are only ever added: they cannot be %', replace(TG_TABLE_NAME, '_', ' '),
    CASE TG_OP WHEN 'UPDATE' THEN 'changed' ELSE 'deleted' END;
END
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ar_internal_metadata; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: countries; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.countries (
    id bigint NOT NULL,
    code character varying(2) NOT NULL,
    name character varying NOT NULL,
    currency character varying(3) NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: countries_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.countries_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: countries_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.countries_id_seq OWNED BY public.countries.id;


--
-- Name: salary_histories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.salary_histories (
    id bigint NOT NULL,
    employee_id bigint NOT NULL,
    country_id bigint NOT NULL,
    job_title_id bigint NOT NULL,
    annual_salary numeric(14,2) NOT NULL,
    currency character varying(3) NOT NULL,
    added_on date NOT NULL,
    reason character varying NOT NULL,
    note text,
    recorded_by_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    review_cycle_id bigint,
    variable_pay_amount numeric(14,2),
    rsu_amount numeric(14,2),
    CONSTRAINT annual_salary_positive CHECK ((annual_salary > (0)::numeric)),
    CONSTRAINT correction_has_a_note CHECK ((((reason)::text <> 'correction'::text) OR (btrim(note) <> ''::text))),
    CONSTRAINT grant_has_rsus CHECK ((((reason)::text <> 'rsu_grant'::text) OR ((rsu_amount IS NOT NULL) AND (review_cycle_id IS NULL)))),
    CONSTRAINT reason_allowed CHECK (((reason)::text = ANY ((ARRAY['joining'::character varying, 'annual_raise'::character varying, 'promotion'::character varying, 'correction'::character varying, 'rsu_grant'::character varying, 'variable_pay'::character varying])::text[]))),
    CONSTRAINT rsu_on_cycle_or_grant CHECK (((rsu_amount IS NULL) OR ((rsu_amount > (0)::numeric) AND ((review_cycle_id IS NOT NULL) OR ((reason)::text = 'rsu_grant'::text))))),
    CONSTRAINT variable_pay_has_amount CHECK ((((reason)::text <> 'variable_pay'::text) OR ((variable_pay_amount IS NOT NULL) AND (review_cycle_id IS NULL)))),
    CONSTRAINT variable_pay_where_given CHECK (((variable_pay_amount IS NULL) OR ((variable_pay_amount > (0)::numeric) AND ((review_cycle_id IS NOT NULL) OR ((reason)::text = ANY ((ARRAY['joining'::character varying, 'variable_pay'::character varying])::text[]))))))
);


--
-- Name: current_salaries; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.current_salaries WITH (security_invoker='true') AS
 SELECT id,
    employee_id,
    country_id,
    job_title_id,
    annual_salary,
    currency,
    added_on,
    reason,
    note,
    recorded_by_id,
    created_at,
    review_cycle_id,
    variable_pay_amount,
    rsu_amount
   FROM public.salary_histories s
  WHERE ((added_on <= ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date) AND (NOT (EXISTS ( SELECT 1
           FROM public.salary_histories later
          WHERE ((later.employee_id = s.employee_id) AND (later.added_on <= ((now() AT TIME ZONE 'Asia/Kolkata'::text))::date) AND (later.id > s.id))))));


--
-- Name: departments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.departments (
    id bigint NOT NULL,
    name character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: departments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.departments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: departments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.departments_id_seq OWNED BY public.departments.id;


--
-- Name: employees; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employees (
    id bigint NOT NULL,
    full_name character varying NOT NULL,
    email character varying NOT NULL,
    country_id bigint NOT NULL,
    employment_type character varying NOT NULL,
    joined_on date NOT NULL,
    last_working_day date,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT employment_type_allowed CHECK (((employment_type)::text = ANY ((ARRAY['full_time'::character varying, 'contractor'::character varying])::text[]))),
    CONSTRAINT leaves_after_joining CHECK ((last_working_day >= joined_on))
);


--
-- Name: employees_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.employees_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: employees_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.employees_id_seq OWNED BY public.employees.id;


--
-- Name: job_titles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_titles (
    id bigint NOT NULL,
    department_id bigint NOT NULL,
    title character varying NOT NULL,
    level integer NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT level_positive CHECK ((level > 0))
);


--
-- Name: job_titles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.job_titles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: job_titles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.job_titles_id_seq OWNED BY public.job_titles.id;


--
-- Name: performance_reviews; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.performance_reviews (
    id bigint NOT NULL,
    review_cycle_id bigint NOT NULL,
    employee_id bigint NOT NULL,
    rating_level_id bigint NOT NULL,
    promoted boolean DEFAULT false NOT NULL,
    rated_on date NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: performance_reviews_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.performance_reviews_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: performance_reviews_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.performance_reviews_id_seq OWNED BY public.performance_reviews.id;


--
-- Name: raise_rule_batches; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raise_rule_batches (
    id bigint NOT NULL,
    review_cycle_id bigint NOT NULL,
    created_by_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL
);


--
-- Name: raise_rule_batches_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raise_rule_batches_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raise_rule_batches_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raise_rule_batches_id_seq OWNED BY public.raise_rule_batches.id;


--
-- Name: raise_rule_lines; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raise_rule_lines (
    id bigint NOT NULL,
    raise_rule_batch_id bigint NOT NULL,
    "position" integer NOT NULL,
    kind character varying NOT NULL,
    rating_level_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
    country_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
    department_ids jsonb DEFAULT '[]'::jsonb NOT NULL,
    raise_percent numeric(5,2),
    promotion_extra_percent numeric(5,2),
    rsu_amount numeric(14,2) DEFAULT NULL::numeric,
    variable_pay_amount numeric(14,2) DEFAULT NULL::numeric,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT amounts_not_negative CHECK (((rsu_amount >= (0)::numeric) AND (variable_pay_amount >= (0)::numeric))),
    CONSTRAINT kind_allowed CHECK (((kind)::text = ANY ((ARRAY['default'::character varying, 'country'::character varying, 'override'::character varying])::text[]))),
    CONSTRAINT promotion_extra_in_range CHECK (((promotion_extra_percent >= (0)::numeric) AND (promotion_extra_percent <= (100)::numeric))),
    CONSTRAINT raise_percent_in_range CHECK (((raise_percent >= (0)::numeric) AND (raise_percent <= (100)::numeric)))
);


--
-- Name: raise_rule_lines_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raise_rule_lines_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raise_rule_lines_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raise_rule_lines_id_seq OWNED BY public.raise_rule_lines.id;


--
-- Name: raise_rules; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.raise_rules (
    id bigint NOT NULL,
    review_cycle_id bigint NOT NULL,
    country_id bigint NOT NULL,
    department_id bigint NOT NULL,
    rating_level_id bigint NOT NULL,
    raise_rule_batch_id bigint NOT NULL,
    raise_rule_line_id bigint NOT NULL,
    raise_percent numeric(5,2) NOT NULL,
    promotion_extra_percent numeric(5,2),
    rsu_amount numeric(14,2) DEFAULT 0.0 NOT NULL,
    variable_pay_amount numeric(14,2) DEFAULT 0.0 NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT amounts_not_negative CHECK (((rsu_amount >= (0)::numeric) AND (variable_pay_amount >= (0)::numeric))),
    CONSTRAINT promotion_extra_in_range CHECK (((promotion_extra_percent >= (0)::numeric) AND (promotion_extra_percent <= (100)::numeric))),
    CONSTRAINT raise_percent_in_range CHECK (((raise_percent >= (0)::numeric) AND (raise_percent <= (100)::numeric)))
);


--
-- Name: raise_rules_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.raise_rules_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: raise_rules_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.raise_rules_id_seq OWNED BY public.raise_rules.id;


--
-- Name: rating_levels; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rating_levels (
    id bigint NOT NULL,
    score integer NOT NULL,
    out_of integer NOT NULL,
    label character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT score_within_scale CHECK (((score >= 1) AND (score <= out_of)))
);


--
-- Name: rating_levels_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.rating_levels_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: rating_levels_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.rating_levels_id_seq OWNED BY public.rating_levels.id;


--
-- Name: review_cycles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review_cycles (
    id bigint NOT NULL,
    name character varying NOT NULL,
    starts_on date NOT NULL,
    ends_on date NOT NULL,
    raise_effective_on date NOT NULL,
    status character varying DEFAULT 'draft'::character varying NOT NULL,
    created_by_id bigint NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL,
    CONSTRAINT dates_in_order CHECK (((starts_on < ends_on) AND (ends_on < raise_effective_on))),
    CONSTRAINT status_allowed CHECK (((status)::text = ANY ((ARRAY['draft'::character varying, 'published'::character varying])::text[])))
);


--
-- Name: review_cycles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_cycles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: review_cycles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_cycles_id_seq OWNED BY public.review_cycles.id;


--
-- Name: salary_histories_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.salary_histories_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: salary_histories_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.salary_histories_id_seq OWNED BY public.salary_histories.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    name character varying NOT NULL,
    email character varying NOT NULL,
    role character varying NOT NULL,
    created_at timestamp(6) without time zone NOT NULL,
    updated_at timestamp(6) without time zone NOT NULL
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.users_id_seq OWNED BY public.users.id;


--
-- Name: countries id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.countries ALTER COLUMN id SET DEFAULT nextval('public.countries_id_seq'::regclass);


--
-- Name: departments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments ALTER COLUMN id SET DEFAULT nextval('public.departments_id_seq'::regclass);


--
-- Name: employees id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees ALTER COLUMN id SET DEFAULT nextval('public.employees_id_seq'::regclass);


--
-- Name: job_titles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_titles ALTER COLUMN id SET DEFAULT nextval('public.job_titles_id_seq'::regclass);


--
-- Name: performance_reviews id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.performance_reviews ALTER COLUMN id SET DEFAULT nextval('public.performance_reviews_id_seq'::regclass);


--
-- Name: raise_rule_batches id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_batches ALTER COLUMN id SET DEFAULT nextval('public.raise_rule_batches_id_seq'::regclass);


--
-- Name: raise_rule_lines id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_lines ALTER COLUMN id SET DEFAULT nextval('public.raise_rule_lines_id_seq'::regclass);


--
-- Name: raise_rules id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules ALTER COLUMN id SET DEFAULT nextval('public.raise_rules_id_seq'::regclass);


--
-- Name: rating_levels id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rating_levels ALTER COLUMN id SET DEFAULT nextval('public.rating_levels_id_seq'::regclass);


--
-- Name: review_cycles id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_cycles ALTER COLUMN id SET DEFAULT nextval('public.review_cycles_id_seq'::regclass);


--
-- Name: salary_histories id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories ALTER COLUMN id SET DEFAULT nextval('public.salary_histories_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users ALTER COLUMN id SET DEFAULT nextval('public.users_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: countries countries_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.countries
    ADD CONSTRAINT countries_pkey PRIMARY KEY (id);


--
-- Name: departments departments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.departments
    ADD CONSTRAINT departments_pkey PRIMARY KEY (id);


--
-- Name: employees employees_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees
    ADD CONSTRAINT employees_pkey PRIMARY KEY (id);


--
-- Name: job_titles job_titles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_titles
    ADD CONSTRAINT job_titles_pkey PRIMARY KEY (id);


--
-- Name: performance_reviews performance_reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.performance_reviews
    ADD CONSTRAINT performance_reviews_pkey PRIMARY KEY (id);


--
-- Name: raise_rule_batches raise_rule_batches_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_batches
    ADD CONSTRAINT raise_rule_batches_pkey PRIMARY KEY (id);


--
-- Name: raise_rule_lines raise_rule_lines_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_lines
    ADD CONSTRAINT raise_rule_lines_pkey PRIMARY KEY (id);


--
-- Name: raise_rules raise_rules_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT raise_rules_pkey PRIMARY KEY (id);


--
-- Name: rating_levels rating_levels_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rating_levels
    ADD CONSTRAINT rating_levels_pkey PRIMARY KEY (id);


--
-- Name: review_cycles review_cycles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_cycles
    ADD CONSTRAINT review_cycles_pkey PRIMARY KEY (id);


--
-- Name: salary_histories salary_histories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories
    ADD CONSTRAINT salary_histories_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: index_countries_on_code; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_countries_on_code ON public.countries USING btree (code);


--
-- Name: index_countries_on_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_countries_on_name ON public.countries USING btree (name);


--
-- Name: index_departments_on_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_departments_on_name ON public.departments USING btree (name);


--
-- Name: index_employees_on_country_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_employees_on_country_id ON public.employees USING btree (country_id);


--
-- Name: index_employees_on_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_employees_on_email ON public.employees USING btree (email);


--
-- Name: index_employees_on_last_working_day; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_employees_on_last_working_day ON public.employees USING btree (last_working_day);


--
-- Name: index_job_titles_on_department_id_and_level; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_job_titles_on_department_id_and_level ON public.job_titles USING btree (department_id, level);


--
-- Name: index_job_titles_on_title; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_job_titles_on_title ON public.job_titles USING btree (title);


--
-- Name: index_performance_reviews_on_employee_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_performance_reviews_on_employee_id ON public.performance_reviews USING btree (employee_id);


--
-- Name: index_performance_reviews_on_rating_level_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_performance_reviews_on_rating_level_id ON public.performance_reviews USING btree (rating_level_id);


--
-- Name: index_performance_reviews_on_review_cycle_id_and_employee_id; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_performance_reviews_on_review_cycle_id_and_employee_id ON public.performance_reviews USING btree (review_cycle_id, employee_id);


--
-- Name: index_raise_rule_batches_on_created_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rule_batches_on_created_by_id ON public.raise_rule_batches USING btree (created_by_id);


--
-- Name: index_raise_rule_batches_on_review_cycle_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rule_batches_on_review_cycle_id ON public.raise_rule_batches USING btree (review_cycle_id);


--
-- Name: index_raise_rule_lines_on_raise_rule_batch_id_and_position; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_raise_rule_lines_on_raise_rule_batch_id_and_position ON public.raise_rule_lines USING btree (raise_rule_batch_id, "position");


--
-- Name: index_raise_rules_on_combination; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rules_on_combination ON public.raise_rules USING btree (review_cycle_id, country_id, department_id, rating_level_id);


--
-- Name: index_raise_rules_on_country_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rules_on_country_id ON public.raise_rules USING btree (country_id);


--
-- Name: index_raise_rules_on_department_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rules_on_department_id ON public.raise_rules USING btree (department_id);


--
-- Name: index_raise_rules_on_raise_rule_batch_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rules_on_raise_rule_batch_id ON public.raise_rules USING btree (raise_rule_batch_id);


--
-- Name: index_raise_rules_on_raise_rule_line_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rules_on_raise_rule_line_id ON public.raise_rules USING btree (raise_rule_line_id);


--
-- Name: index_raise_rules_on_rating_level_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_raise_rules_on_rating_level_id ON public.raise_rules USING btree (rating_level_id);


--
-- Name: index_rating_levels_on_score; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_rating_levels_on_score ON public.rating_levels USING btree (score);


--
-- Name: index_review_cycles_on_created_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_review_cycles_on_created_by_id ON public.review_cycles USING btree (created_by_id);


--
-- Name: index_review_cycles_on_name; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_review_cycles_on_name ON public.review_cycles USING btree (name);


--
-- Name: index_review_cycles_on_starts_on; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_review_cycles_on_starts_on ON public.review_cycles USING btree (starts_on);


--
-- Name: index_salary_histories_on_country_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_salary_histories_on_country_id ON public.salary_histories USING btree (country_id);


--
-- Name: index_salary_histories_on_employee_id_and_added_on; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_salary_histories_on_employee_id_and_added_on ON public.salary_histories USING btree (employee_id, added_on);


--
-- Name: index_salary_histories_on_job_title_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_salary_histories_on_job_title_id ON public.salary_histories USING btree (job_title_id);


--
-- Name: index_salary_histories_on_reason_and_added_on; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_salary_histories_on_reason_and_added_on ON public.salary_histories USING btree (reason, added_on);


--
-- Name: index_salary_histories_on_recorded_by_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_salary_histories_on_recorded_by_id ON public.salary_histories USING btree (recorded_by_id);


--
-- Name: index_salary_histories_on_review_cycle_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX index_salary_histories_on_review_cycle_id ON public.salary_histories USING btree (review_cycle_id);


--
-- Name: index_users_on_email; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX index_users_on_email ON public.users USING btree (email);


--
-- Name: one_line_per_cycle; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX one_line_per_cycle ON public.salary_histories USING btree (employee_id, review_cycle_id) WHERE (review_cycle_id IS NOT NULL);


--
-- Name: performance_reviews append_only_rows; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_rows BEFORE DELETE OR UPDATE ON public.performance_reviews FOR EACH ROW EXECUTE FUNCTION public.refuse_change();


--
-- Name: raise_rule_batches append_only_rows; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_rows BEFORE DELETE OR UPDATE ON public.raise_rule_batches FOR EACH ROW EXECUTE FUNCTION public.refuse_change();


--
-- Name: raise_rule_lines append_only_rows; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_rows BEFORE DELETE OR UPDATE ON public.raise_rule_lines FOR EACH ROW EXECUTE FUNCTION public.refuse_change();


--
-- Name: raise_rules append_only_rows; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_rows BEFORE DELETE OR UPDATE ON public.raise_rules FOR EACH ROW EXECUTE FUNCTION public.refuse_change();


--
-- Name: salary_histories append_only_rows; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_rows BEFORE DELETE OR UPDATE ON public.salary_histories FOR EACH ROW EXECUTE FUNCTION public.refuse_change();


--
-- Name: performance_reviews append_only_table; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_table BEFORE TRUNCATE ON public.performance_reviews FOR EACH STATEMENT EXECUTE FUNCTION public.refuse_change();


--
-- Name: raise_rule_batches append_only_table; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_table BEFORE TRUNCATE ON public.raise_rule_batches FOR EACH STATEMENT EXECUTE FUNCTION public.refuse_change();


--
-- Name: raise_rule_lines append_only_table; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_table BEFORE TRUNCATE ON public.raise_rule_lines FOR EACH STATEMENT EXECUTE FUNCTION public.refuse_change();


--
-- Name: raise_rules append_only_table; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_table BEFORE TRUNCATE ON public.raise_rules FOR EACH STATEMENT EXECUTE FUNCTION public.refuse_change();


--
-- Name: salary_histories append_only_table; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER append_only_table BEFORE TRUNCATE ON public.salary_histories FOR EACH STATEMENT EXECUTE FUNCTION public.refuse_change();


--
-- Name: salary_histories no_back_dating; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER no_back_dating BEFORE INSERT ON public.salary_histories FOR EACH ROW EXECUTE FUNCTION public.refuse_back_dated_pay();


--
-- Name: raise_rule_lines fk_rails_05c1f6c375; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_lines
    ADD CONSTRAINT fk_rails_05c1f6c375 FOREIGN KEY (raise_rule_batch_id) REFERENCES public.raise_rule_batches(id);


--
-- Name: raise_rules fk_rails_11d831471c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT fk_rails_11d831471c FOREIGN KEY (raise_rule_line_id) REFERENCES public.raise_rule_lines(id);


--
-- Name: performance_reviews fk_rails_1508abd8e5; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.performance_reviews
    ADD CONSTRAINT fk_rails_1508abd8e5 FOREIGN KEY (review_cycle_id) REFERENCES public.review_cycles(id);


--
-- Name: review_cycles fk_rails_3456e541e1; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review_cycles
    ADD CONSTRAINT fk_rails_3456e541e1 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: salary_histories fk_rails_40f071312f; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories
    ADD CONSTRAINT fk_rails_40f071312f FOREIGN KEY (country_id) REFERENCES public.countries(id);


--
-- Name: raise_rules fk_rails_424ef3e7bf; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT fk_rails_424ef3e7bf FOREIGN KEY (department_id) REFERENCES public.departments(id);


--
-- Name: salary_histories fk_rails_47d0b03983; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories
    ADD CONSTRAINT fk_rails_47d0b03983 FOREIGN KEY (recorded_by_id) REFERENCES public.users(id);


--
-- Name: performance_reviews fk_rails_5a077795a8; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.performance_reviews
    ADD CONSTRAINT fk_rails_5a077795a8 FOREIGN KEY (employee_id) REFERENCES public.employees(id);


--
-- Name: raise_rules fk_rails_76b9ddc7b3; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT fk_rails_76b9ddc7b3 FOREIGN KEY (rating_level_id) REFERENCES public.rating_levels(id);


--
-- Name: raise_rule_batches fk_rails_7cf696c06c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_batches
    ADD CONSTRAINT fk_rails_7cf696c06c FOREIGN KEY (review_cycle_id) REFERENCES public.review_cycles(id);


--
-- Name: raise_rules fk_rails_81e259d39a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT fk_rails_81e259d39a FOREIGN KEY (review_cycle_id) REFERENCES public.review_cycles(id);


--
-- Name: salary_histories fk_rails_898a7f469a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories
    ADD CONSTRAINT fk_rails_898a7f469a FOREIGN KEY (job_title_id) REFERENCES public.job_titles(id);


--
-- Name: performance_reviews fk_rails_99e775a037; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.performance_reviews
    ADD CONSTRAINT fk_rails_99e775a037 FOREIGN KEY (rating_level_id) REFERENCES public.rating_levels(id);


--
-- Name: salary_histories fk_rails_a3b36de813; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories
    ADD CONSTRAINT fk_rails_a3b36de813 FOREIGN KEY (employee_id) REFERENCES public.employees(id);


--
-- Name: salary_histories fk_rails_a5642d546c; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_histories
    ADD CONSTRAINT fk_rails_a5642d546c FOREIGN KEY (review_cycle_id) REFERENCES public.review_cycles(id);


--
-- Name: job_titles fk_rails_a89cac1a3a; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_titles
    ADD CONSTRAINT fk_rails_a89cac1a3a FOREIGN KEY (department_id) REFERENCES public.departments(id);


--
-- Name: raise_rules fk_rails_c7612dd093; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT fk_rails_c7612dd093 FOREIGN KEY (country_id) REFERENCES public.countries(id);


--
-- Name: raise_rule_batches fk_rails_cc1e1be6a2; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rule_batches
    ADD CONSTRAINT fk_rails_cc1e1be6a2 FOREIGN KEY (created_by_id) REFERENCES public.users(id);


--
-- Name: raise_rules fk_rails_e317b592c4; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.raise_rules
    ADD CONSTRAINT fk_rails_e317b592c4 FOREIGN KEY (raise_rule_batch_id) REFERENCES public.raise_rule_batches(id);


--
-- Name: employees fk_rails_eb26439f43; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees
    ADD CONSTRAINT fk_rails_eb26439f43 FOREIGN KEY (country_id) REFERENCES public.countries(id);


--
-- Name: ar_internal_metadata; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.ar_internal_metadata ENABLE ROW LEVEL SECURITY;

--
-- Name: countries; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.countries ENABLE ROW LEVEL SECURITY;

--
-- Name: departments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.departments ENABLE ROW LEVEL SECURITY;

--
-- Name: employees; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;

--
-- Name: job_titles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.job_titles ENABLE ROW LEVEL SECURITY;

--
-- Name: performance_reviews; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.performance_reviews ENABLE ROW LEVEL SECURITY;

--
-- Name: raise_rule_batches; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raise_rule_batches ENABLE ROW LEVEL SECURITY;

--
-- Name: raise_rule_lines; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raise_rule_lines ENABLE ROW LEVEL SECURITY;

--
-- Name: raise_rules; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.raise_rules ENABLE ROW LEVEL SECURITY;

--
-- Name: rating_levels; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.rating_levels ENABLE ROW LEVEL SECURITY;

--
-- Name: review_cycles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.review_cycles ENABLE ROW LEVEL SECURITY;

--
-- Name: salary_histories; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.salary_histories ENABLE ROW LEVEL SECURITY;

--
-- Name: schema_migrations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.schema_migrations ENABLE ROW LEVEL SECURITY;

--
-- Name: users; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

--
-- PostgreSQL database dump complete
--

SET search_path TO "$user", public;

INSERT INTO "schema_migrations" (version) VALUES
('20261227223000'),
('20261227170000'),
('20261227110000'),
('20261227104000'),
('20261227103000'),
('20261227102000'),
('20261227101000'),
('20261227100000'),
('20261227094500'),
('20261227094000'),
('20261227093500');

