# Reads a list's filters from the address. Anything in the wrong shape
# (page[]=2, a nested hash) counts as not given: a bad link shows the plain
# list, never an error.
module ListParams
  # Far past any last page, and still a number the database can skip to.
  MAX_PAGE = 100_000

  private

  # "IN,US", or repeated values: country[]=IN&country[]=US.
  def list(key)
    values = params[key].is_a?(Array) ? params[key] : [ params[key] ]
    values.grep(String).flat_map { |value| value.split(",") }.map(&:strip).reject(&:empty?)
  end

  def text(key) = params[key].is_a?(String) ? params[key].strip : ""
  def number(key, default) = Integer(text(key), 10, exception: false) || default

  def date(key)
    Date.iso8601(text(key))
  rescue Date::Error
    nil
  end

  def page = number(:page, 1).clamp(1, MAX_PAGE)
end
