require "anthropic"

module Ai
  # Optional "Ask about our next stop" helper.
  #   1. Claude turns the passenger's request into structured preferences (JSON schema).
  #   2. Rails re-runs the planner with those preferences — reachability, connector
  #      compatibility, and station facts stay in Ruby.
  #   3. Claude explains the ranked result using only the facts Rails hands it.
  class StopAssistant
    MODEL = :"claude-opus-5-5"
    BETAS = [ "server-side-fallback-2026-07-01" ].freeze

    EXTRACT_SYSTEM = <<~PROMPT.freeze
      You convert a road-trip passenger's request about their next EV charging stop into preference settings.
      Use "required" only when they clearly insist (must, need, only); "preferred" for wishes (if possible, ideally, would be nice);
      "ignore" when they don't mention it. "Fast" with no number means min_kw 100 (the car's own cap is 100 kW).
      Short detour wishes map to max_extra_minutes (e.g. "close to the highway" = 5).
      Put anything these fields can't express (food, coffee, shade, safety, lighting, price, wait time, reviews) in unsupported_requests.
    PROMPT

    EXPLAIN_SYSTEM = <<~PROMPT.freeze
      You help a passenger on an EV road trip choose the next charging stop. You receive JSON produced by the trip planner.
      Rules:
      - Report only facts present in the JSON. Never add station details, amenities, prices, or opening hours from your own knowledge.
      - The planner already decided reachability, connector compatibility, and the ranking. Explain it; don't re-rank or override it.
      - Battery arrival figures are estimates; say so once.
      - For every preference whose check is "unknown" for the recommended stop, say it couldn't be verified. Name every item in unsupported_requests as something the data can't check.
      - If the backup status isn't "ok", say clearly that there's no (different-site) backup reachable under current assumptions.
      - Plain text, no markdown headings, at most 120 words. Lead with the recommendation.
    PROMPT

    def self.available?
      ENV["ANTHROPIC_API_KEY"].present?
    end

    def initialize(plan:, trip: nil, plan_params: nil)
      @base_plan = plan
      @trip = trip
      @plan_params = plan_params
      @client = Anthropic::Client.new(api_key: ENV["ANTHROPIC_API_KEY"])
    end

    def call(question)
      prefs = extract(question)
      plan = @trip ? PlanService.new(trip: @trip, params: @plan_params, preferences: prefs).call : @base_plan
      facts = facts_for(question, prefs, plan)
      {
        preferences: prefs,
        primary: plan[:primary],
        backup: plan[:backup],
        backup_status: plan[:backup_status],
        alternatives: plan[:alternatives],
        notes: plan[:notes],
        unverified: unverified(prefs, plan[:primary]),
        explanation: explain(facts),
        model: MODEL.to_s
      }
    rescue Anthropic::Errors::APIStatusError => e
      raise HttpJson::Error.new("AI assistant error (HTTP #{e.status})", status: e.status)
    rescue Anthropic::Errors::APIConnectionError
      raise HttpJson::Error, "AI assistant unreachable"
    end

    private

    def extract(question)
      msg = create(
        system: EXTRACT_SYSTEM,
        content: "Passenger request: #{question}",
        max_tokens: 2000,
        format: { type: :json_schema, schema: Preferences::SCHEMA }
      )
      JSON.parse(text_of(msg))
    rescue JSON::ParserError
      raise HttpJson::Error, "AI assistant returned unreadable preferences"
    end

    def explain(facts)
      msg = create(system: EXPLAIN_SYSTEM, content: JSON.generate(facts), max_tokens: 4000)
      text_of(msg).strip
    end

    def create(system:, content:, max_tokens:, format: nil)
      output_config = { effort: :low }
      output_config[:format_] = format if format
      msg = @client.beta.messages.create(
        model: MODEL,
        max_tokens: max_tokens,
        betas: BETAS,
        fallbacks: :default,
        output_config: output_config,
        system_: system,
        messages: [ { role: "user", content: content } ]
      )
      raise HttpJson::Error, "The AI assistant declined this request." if msg.stop_reason == :refusal

      msg
    end

    def text_of(msg)
      msg.content.select { |b| b.type == :text }.map(&:text).join
    end

    def station_facts(s)
      return nil unless s

      {
        name: s[:name], network: s[:network], address: s[:address],
        why_ranked: s[:reason],
        miles_ahead: s.dig(:leg, :miles_from_here), extra_minutes: s.dig(:leg, :extra_minutes),
        estimated_arrival_battery_pct: s.dig(:leg, :arrival_pct),
        compatible_ports: s.dig(:compatible, :ports), rated_kw: s.dig(:compatible, :max_kw),
        port_availability: s.dig(:availability, :label), availability_as_of: s.dig(:availability, :as_of),
        restroom: s.dig(:amenities, :restroom),
        payment: s[:payment]&.slice(:accepts_credit, :accepts_debit, :accepts_nfc, :cards, :pricing),
        hours: s.dig(:hours, :text), access: s[:access]&.slice(:public, :restricted, :detail),
        preference_check: s.dig(:preference_check, "results"),
        via_primary: s[:via_primary]
      }.compact
    end

    def facts_for(question, prefs, plan)
      {
        question: question,
        preferences: prefs,
        headline: plan[:headline],
        recommended: station_facts(plan[:primary]),
        backup_status: plan[:backup_status],
        backup: station_facts(plan[:backup]),
        alternatives: Array(plan[:alternatives]).map { |s| station_facts(s) },
        planner_notes: plan[:notes],
        unsupported_requests: prefs["unsupported_requests"]
      }
    end

    def unverified(prefs, primary)
      list = Array(prefs["unsupported_requests"]).map { |r| "#{r} (no data source)" }
      return list unless primary

      checks = primary.dig(:preference_check, "results") || {}
      list + checks.select { |_, v| v == "unknown" }.keys.map { |k| "#{k.tr("_", " ")} (not listed for this station)" }
    end
  end
end
