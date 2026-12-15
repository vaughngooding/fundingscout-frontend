-- 20261214_funding_types_late_stage
--
-- Context: the funding-type filter UI stopped at series-d while the pipeline
-- classifies rounds into 15 types (growth, series-e, series-f, debt, …).
-- Onboarding also forced users to pick at least one type, so nobody could
-- land on "any" (= empty array) by choice. Net effect: a user who ticked
-- every box was silently excluded from series-e / series-f / growth — in the
-- 90 days to 2026-12-14 that was 204 of 458 rounds ≥ $50M (45%).
--
-- 1. Backfill: anyone who selected series-d also gets series-e, series-f and
--    growth. Nobody picked series-d as a ceiling; it was the last box.
-- 2. notify_onboarding_complete(): fire on the first time EITHER funding_types
--    OR countries becomes non-empty, so users who pick "Any" for round types
--    (stored as '{}') still produce the Slack signup notification. Render
--    "Any" in the summary instead of an empty Stages line.
-- 3. Same function: read the Slack webhook from Vault (secret
--    `slack_onboarding_webhook`) instead of a literal in the function body.
--    The secret already exists in prod; create it with vault.create_secret()
--    before applying this elsewhere.
--
-- Matching semantics are unchanged: match_funding_to_users() already treats
-- funding_types = '{}' as every type.

-- ---------------------------------------------------------------------------
-- 1. Backfill late-stage types for users who selected series-d
-- ---------------------------------------------------------------------------

update public.user_preferences
set funding_types =
  funding_types
  || case when 'series-e' = any(funding_types) then '{}'::text[] else array['series-e'] end
  || case when 'series-f' = any(funding_types) then '{}'::text[] else array['series-f'] end
  || case when 'growth'   = any(funding_types) then '{}'::text[] else array['growth']   end
where funding_types is not null
  and 'series-d' = any(funding_types)
  and not (funding_types @> array['series-e', 'series-f', 'growth']);

-- ---------------------------------------------------------------------------
-- 2. Onboarding-complete Slack notification: tolerate "Any" round types
-- ---------------------------------------------------------------------------

create or replace function public.notify_onboarding_complete()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'extensions'
as $function$
declare
  webhook_url text;
  payload jsonb;
  user_email text;
  user_name text;
  user_plan text;
  filter_summary text;
  channels_summary text;
  old_types_empty boolean;
  new_types_set boolean;
  old_countries_empty boolean;
  new_countries_set boolean;
begin
  -- Fire once, on the first transition from "no filters yet" to "filters
  -- set". Onboarding writes funding_types and countries in one upsert, so a
  -- row only crosses this edge once. funding_types alone is not enough:
  -- "Any round type" is stored as '{}' and would never trip it, so countries
  -- (required in onboarding) is the second signal.
  old_types_empty     := (OLD.funding_types is null or array_length(OLD.funding_types, 1) is null);
  new_types_set       := (NEW.funding_types is not null and array_length(NEW.funding_types, 1) > 0);
  old_countries_empty := (OLD.countries is null or array_length(OLD.countries, 1) is null);
  new_countries_set   := (NEW.countries is not null and array_length(NEW.countries, 1) > 0);

  if (old_types_empty and new_types_set) or (old_countries_empty and new_countries_set) then
    select decrypted_secret into webhook_url
      from vault.decrypted_secrets
      where name = 'slack_onboarding_webhook'
      limit 1;
    if webhook_url is null then
      raise warning 'notify_onboarding_complete: vault secret slack_onboarding_webhook not set; skipping';
      return NEW;
    end if;

    select email, full_name, plan
      into user_email, user_name, user_plan
      from profiles where id = NEW.user_id;

    filter_summary := '';
    if NEW.min_amount is not null and NEW.max_amount is not null then
      filter_summary := filter_summary || '$' || (NEW.min_amount / 1000000) || 'M – $' || (NEW.max_amount / 1000000) || 'M';
    elsif NEW.min_amount is not null then
      filter_summary := filter_summary || '$' || (NEW.min_amount / 1000000) || 'M+';
    end if;
    if new_types_set then
      filter_summary := filter_summary || E'\n*Stages:* ' || array_to_string(NEW.funding_types, ', ');
    else
      filter_summary := filter_summary || E'\n*Stages:* Any';
    end if;
    if new_countries_set then
      filter_summary := filter_summary || E'\n*Countries:* ' || array_to_string(NEW.countries, ', ');
    end if;
    if NEW.industries is not null and array_length(NEW.industries, 1) > 0 then
      filter_summary := filter_summary || E'\n*Industries:* ' || array_to_string(NEW.industries, ', ');
    end if;

    channels_summary := '';
    if NEW.slack_webhook_url is not null or NEW.slack_channel_email is not null then
      channels_summary := channels_summary || ':slack: Slack ';
    end if;
    if NEW.teams_webhook_url is not null or NEW.teams_channel_email is not null then
      channels_summary := channels_summary || '🟦 Teams ';
    end if;
    if NEW.telegram_chat_id is not null then
      channels_summary := channels_summary || '✈️ Telegram ';
    end if;
    if NEW.phone_verified = true and NEW.phone_number is not null then
      channels_summary := channels_summary || '📱 SMS ';
    end if;
    if channels_summary = '' then
      channels_summary := '_(none yet — email digest only)_';
    end if;

    payload := jsonb_build_object(
      'text', '📋 ' || user_email || ' completed onboarding',
      'blocks', jsonb_build_array(
        jsonb_build_object(
          'type', 'header',
          'text', jsonb_build_object('type', 'plain_text', 'text', '📋 Onboarding complete')
        ),
        jsonb_build_object(
          'type', 'section',
          'fields', jsonb_build_array(
            jsonb_build_object('type', 'mrkdwn', 'text', '*Email:*' || E'\n' || user_email),
            jsonb_build_object('type', 'mrkdwn', 'text', '*Name:*' || E'\n' || coalesce(user_name, '(not set)')),
            jsonb_build_object('type', 'mrkdwn', 'text', '*Plan:*' || E'\n' || coalesce(user_plan, 'free')),
            jsonb_build_object('type', 'mrkdwn', 'text', '*LinkedIn:*' || E'\n' || coalesce(NEW.linkedin_url, '_(not set)_'))
          )
        ),
        jsonb_build_object(
          'type', 'section',
          'text', jsonb_build_object('type', 'mrkdwn', 'text', '*Filters:*' || E'\n' || coalesce(nullif(filter_summary, ''), '_(none)_'))
        ),
        jsonb_build_object(
          'type', 'section',
          'text', jsonb_build_object('type', 'mrkdwn', 'text', '*Channels:* ' || channels_summary)
        )
      )
    );

    perform net.http_post(
      url := webhook_url,
      body := payload,
      headers := '{"Content-Type": "application/json"}'::jsonb
    );
  end if;

  return NEW;
exception when others then
  raise warning 'notify_onboarding_complete failed: %', sqlerrm;
  return NEW;
end;
$function$;
