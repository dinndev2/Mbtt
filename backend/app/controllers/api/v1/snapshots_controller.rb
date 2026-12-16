require "stringio"
require "zlib"

class Api::V1::SnapshotsController < ApplicationsController
  def show
    set_vary_accept_encoding
    snapshot = SnapshotBuilder.new.call(request: request)
    etag = %("#{snapshot.fetch(:version)}")
    response.headers["ETag"] = etag

    return head :not_modified if etag_matches?(request.headers["If-None-Match"], etag)

    body = ActiveSupport::JSON.encode(snapshot)
    if gzip_accepted?
      response.headers["Content-Encoding"] = "gzip"
      body = gzip(body)
      render body: body, content_type: "application/json"
    else
      render json: snapshot
    end
  end

  def version
    snapshot = SnapshotBuilder.new.call(request: request)
    render json: { version: snapshot.fetch(:version), generated_at: snapshot.fetch(:generated_at) }
  end

  private

  def etag_matches?(header, etag)
    header.to_s.split(",").any? do |candidate|
      candidate = candidate.strip
      candidate == "*" || candidate.delete_prefix("W/") == etag
    end
  end

  def gzip_accepted?
    encodings = request.headers["Accept-Encoding"].to_s.split(",").filter_map do |encoding|
      name, *parameters = encoding.strip.split(";")
      name = name.downcase
      next unless %w[gzip *].include?(name)

      quality = parameters.find { |parameter| parameter.strip.split("=", 2).first.strip.casecmp?("q") }
      quality_value = quality&.split("=", 2)&.at(1)&.strip
      quality_value = "1" if quality.nil?
      quality_value = "0" unless quality_value&.match?(/\A(?:0(?:\.\d{0,3})?|1(?:\.0{0,3})?)\z/)
      [ name, quality_value.to_f ]
    end

    gzip = encodings.find { |name, _quality| name == "gzip" }
    return gzip.last.positive? if gzip

    wildcard = encodings.find { |name, _quality| name == "*" }
    wildcard&.last&.positive? || false
  end

  def set_vary_accept_encoding
    vary = response.headers["Vary"].to_s.split(",").map(&:strip)
    vary << "Accept-Encoding" unless vary.any? { |value| value.casecmp?("Accept-Encoding") }
    response.headers["Vary"] = vary.join(", ")
  end

  def gzip(body)
    io = StringIO.new
    writer = Zlib::GzipWriter.new(io)
    writer.write(body)
    writer.close
    io.string
  end
end
