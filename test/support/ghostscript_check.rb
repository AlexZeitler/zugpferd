require "open3"

module GhostscriptCheck
  # @return [Boolean] true if gs runs
  def self.available?
    _, _, status = Open3.capture3("gs", "--version")
    status.success?
  rescue Errno::ENOENT
    false
  end
end
