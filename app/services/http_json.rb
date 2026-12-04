require "net/http"
require "json"

# Minimal JSON-over-HTTP helper. Errors never include request URLs or headers,
# so API keys can't leak into logs or API responses.
module HttpJson
  class Error < StandardError
    attr_reader :status

    def initialize(message, status: nil)
      super(message)
      @status = status
    end
  end

  module_function

  def post(url, body:, headers: {}, form: false, timeout: 20, label: "API")
    uri = URI(url)
    req = Net::HTTP::Post.new(uri)
    headers.each { |k, v| req[k] = v }
    if form
      req.set_form_data(body)
    else
      req["Content-Type"] = "application/json"
      req.body = JSON.generate(body)
    end
    perform(uri, req, timeout, label)
  end

  def get(url, headers: {}, timeout: 20, label: "API")
    uri = URI(url)
    req = Net::HTTP::Get.new(uri)
    headers.each { |k, v| req[k] = v }
    perform(uri, req, timeout, label)
  end

  def perform(uri, req, timeout, label)
    res = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 8, read_timeout: timeout) do |http|
      http.request(req)
    end
    unless res.is_a?(Net::HTTPSuccess)
      msg = error_message(res.body)
      raise Error.new("#{label} returned HTTP #{res.code}#{": #{msg}" if msg}", status: res.code.to_i)
    end
    res.body.present? ? JSON.parse(res.body) : {}
  rescue JSON::ParserError
    raise Error.new("#{label} returned a non-JSON response")
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError => e
    raise Error.new("#{label} request failed (#{e.class.name.demodulize})")
  end

  # Handles {"error": "text"}, {"error": {"code":, "message":}} and {"errors": [...]}.
  def error_message(body)
    parsed = JSON.parse(body.to_s)
    return unless parsed.is_a?(Hash)

    err = parsed["error"]
    msg = err.is_a?(Hash) ? (err["message"] || err["status"]) : err
    msg ||= Array(parsed["errors"]).first
    msg.is_a?(String) ? msg.first(300) : nil
  rescue JSON::ParserError
    nil
  end
end
