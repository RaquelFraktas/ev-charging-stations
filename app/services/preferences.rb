# Checks a station against structured stop preferences using only data we hold.
# Every check answers "yes", "no", or "unknown" — unknown is never treated as yes.
module Preferences
  LEVELS = %w[required preferred ignore].freeze

  # JSON schema the model fills in (structured outputs). Rails, not the model,
  # applies these to the data.
  SCHEMA = {
    type: "object",
    additionalProperties: false,
    required: %w[restroom card_payment contactless_payment available_now min_kw max_extra_minutes prefer_networks avoid_networks unsupported_requests],
    properties: {
      restroom: { type: "string", enum: LEVELS },
      card_payment: { type: "string", enum: LEVELS },
      contactless_payment: { type: "string", enum: LEVELS },
      available_now: { type: "string", enum: LEVELS },
      min_kw: { type: [ "number", "null" ] },
      max_extra_minutes: { type: [ "number", "null" ] },
      prefer_networks: { type: "array", items: { type: "string" } },
      avoid_networks: { type: "array", items: { type: "string" } },
      unsupported_requests: {
        type: "array", items: { type: "string" },
        description: "Wishes the listed fields can't express (food, shade, safety, wait time, price, etc.), in a few words each"
      }
    }
  }.freeze

  module_function

  def check(view, prefs)
    prefs = prefs.transform_keys(&:to_s)
    out = {}
    out["restroom"] = tri(view.dig(:amenities, :restroom)) unless prefs["restroom"] == "ignore"
    out["card_payment"] = card(view) unless prefs["card_payment"] == "ignore"
    out["contactless_payment"] = contactless(view) unless prefs["contactless_payment"] == "ignore"
    unless prefs["available_now"] == "ignore"
      out["available_now"] = { "available" => "yes", "occupied" => "no" }.fetch(view.dig(:availability, :status), "unknown")
    end
    if prefs["min_kw"]
      kw = view.dig(:compatible, :max_kw)
      out["min_kw"] = kw.nil? ? "unknown" : (kw >= prefs["min_kw"].to_f ? "yes" : "no")
    end
    if prefs["max_extra_minutes"]
      out["max_extra_minutes"] = view.dig(:leg, :extra_minutes).to_f <= prefs["max_extra_minutes"].to_f ? "yes" : "no"
    end
    net = "#{view[:network]} #{view[:name]}".downcase
    if Array(prefs["avoid_networks"]).any?
      out["avoid_networks"] = Array(prefs["avoid_networks"]).any? { |n| net.include?(n.downcase) } ? "no" : (view[:network] ? "yes" : "unknown")
    end
    if Array(prefs["prefer_networks"]).any?
      out["prefer_networks"] = Array(prefs["prefer_networks"]).any? { |n| net.include?(n.downcase) } ? "yes" : (view[:network] ? "no" : "unknown")
    end
    { "levels" => prefs.slice("restroom", "card_payment", "contactless_payment", "available_now"), "results" => out }
  end

  HARD = %w[min_kw max_extra_minutes avoid_networks].freeze

  def excluded?(check)
    results = check["results"]
    return true if HARD.any? { |k| results[k] == "no" }

    check["levels"].any? { |k, level| level == "required" && results[k] == "no" }
  end

  def penalty(check)
    results = check["results"]
    total = 0.0
    check["levels"].each do |k, level|
      case [ level, results[k] ]
      in [ "required", "unknown" ] then total += 6
      in [ "preferred", "no" ] then total += 8
      in [ "preferred", "unknown" ] then total += 3
      else nil
      end
    end
    total -= 4 if results["prefer_networks"] == "yes"
    total
  end

  def tri(value)
    value.nil? ? "unknown" : (value ? "yes" : "no")
  end

  def card(view)
    p = view[:payment] || {}
    cards = Array(p[:cards]).join(" ")
    return "yes" if p[:accepts_credit] || p[:accepts_debit] || cards.match?(/visa|mastercard|american express|discover|credit|debit/i)
    return "no" if p[:accepts_credit] == false && p[:accepts_debit] == false

    "unknown"
  end

  def contactless(view)
    p = view[:payment] || {}
    return "yes" if p[:accepts_nfc] || Array(p[:cards]).join(" ").match?(/apple pay|google pay/i)
    return "no" if p[:accepts_nfc] == false

    "unknown"
  end
end
