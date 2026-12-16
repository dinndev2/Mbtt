class ProximityResultSerializer < ApplicationSerializer
  def as_json
    result = record
    payload = {
      id: result.id,
      name: result.name,
      latitude: result.latitude,
      longitude: result.longitude,
      distance_meters: context[:distance_meters] || result.distance_meters.to_f
    }

    return payload unless context[:kind] == :terminal

    legs = context[:schedule_legs] || []
    payload.merge(
      operating_hours: operating_hours(legs),
      open_status: open_status(legs)
    )
  end

  private

  def record
    context[:result]&.record || @record.record
  end

  def operating_hours(legs)
    legs.filter_map do |leg|
      next if leg.service_start.blank? || leg.service_end.blank?

      { start: leg.service_start, end: leg.service_end }
    end.uniq.sort_by { |hours| [hours[:start], hours[:end]] }
  end

  def open_status(legs)
    return "unknown" if legs.empty?

    current_time = Time.current.in_time_zone("Asia/Manila")
    current_minutes = current_time.hour * 60 + current_time.min
    today = current_time.strftime("%A").downcase
    yesterday = (current_time.to_date - 1).strftime("%A").downcase
    schedules = legs.map { |leg| schedule_for(leg) }
    return "open" if schedules.compact.any? do |schedule|
      days, start_minute, end_minute = schedule
      schedule_active_now?(days, today, yesterday, current_minutes, start_minute, end_minute)
    end

    schedules.any? && schedules.all?(&:present?) ? "closed" : "unknown"
  end

  def schedule_for(leg)
    return nil unless leg.schedule_confidence.in?(%w[published reported])
    return nil if leg.service_start.blank? || leg.service_end.blank?

    days = service_days(leg.service_days)
    start_minute = minutes_after_midnight(leg.service_start)
    end_minute = minutes_after_midnight(leg.service_end)
    return nil if days.nil? || start_minute.nil? || end_minute.nil?

    [days, start_minute, end_minute]
  end

  def service_days(raw_days)
    return nil if raw_days.blank?

    normalized = raw_days.downcase.gsub(/[–—]/, "-").strip
    return %w[monday tuesday wednesday thursday friday saturday sunday] if normalized.in?(%w[daily everyday every-day])

    if normalized.match?(/\A(mon|monday)-(fri|friday)\z/)
      return %w[monday tuesday wednesday thursday friday]
    end
    if normalized.match?(/\A(mon|monday)-(sat|saturday)\z/)
      return %w[monday tuesday wednesday thursday friday saturday]
    end

    tokens = normalized.split(/[\s,;|]+/).reject(&:empty?)
    names = %w[monday tuesday wednesday thursday friday saturday sunday]
    abbreviations = names.zip(%w[mon tue wed thu fri sat sun]).to_h
    parsed = tokens.map { |token| names.include?(token) ? token : abbreviations[token] }
    parsed.all? ? parsed.uniq : nil
  end

  def minutes_after_midnight(value)
    match = /\A([01]\d|2[0-3]):([0-5]\d)\z/.match(value.to_s)
    match && match[1].to_i * 60 + match[2].to_i
  end

  def schedule_active_now?(days, today, yesterday, current, opening, closing)
    if closing < opening
      (days.include?(today) && current >= opening) || (days.include?(yesterday) && current <= closing)
    else
      days.include?(today) && current.between?(opening, closing)
    end
  end
end
