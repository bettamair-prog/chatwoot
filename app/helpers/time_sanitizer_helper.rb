module TimeSanitizerHelper
  # Safely parse an external timestamp string.
  # Returns nil if blank/invalid. Caps future times at current time (defensive against clock skew).
  def safe_parse_external_time(value)
    return nil if value.blank?
    t = Time.parse(value) rescue nil
    return nil unless t
    t > Time.current ? Time.current : t
  end

  # Choose external time if valid, else fallback.
  def prefer_external_time(external_value, fallback_time)
    safe_parse_external_time(external_value) || fallback_time
  end
end
