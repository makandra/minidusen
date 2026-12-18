module Minidusen

  class QuerySizeExceeded < StandardError; end

  class << self

    # Every word in a query adds a condition that the database checks against every row,
    # and on PostgreSQL long words are expensive, too. So we limit the number of characters
    # in a query. Set to nil to allow queries of any size.
    attr_accessor :max_query_size

    # What to do with a query longer than max_query_size:
    # :error raises Minidusen::QuerySizeExceeded, :truncate cuts the query to max_query_size.
    attr_reader :on_query_size_exceeded

    def on_query_size_exceeded=(value)
      unless [:error, :truncate].include?(value)
        raise ArgumentError, "Minidusen.on_query_size_exceeded must be :error or :truncate, but is #{value.inspect}"
      end
      @on_query_size_exceeded = value
    end

  end

  self.max_query_size = 128
  self.on_query_size_exceeded = :truncate

  module QuerySize
    extend self

    # The strings of a query count together, as if separated by spaces like the words of a query string.
    # Truncating keeps the strings that fit, cuts the first string that doesn't fit and drops the rest.
    def limit(strings)
      max_size = Minidusen.max_query_size
      size = strings.sum(&:size) + [strings.size - 1, 0].max
      return strings if max_size.nil? || size <= max_size

      if Minidusen.on_query_size_exceeded == :truncate
        remaining = max_size
        kept = []
        strings.each do |string|
          remaining -= 1 if kept.any?
          break if remaining <= 0
          kept << string[0, remaining]
          remaining -= kept.last.size
        end
        kept
      else
        raise QuerySizeExceeded, "Query has #{size} characters, but Minidusen.max_query_size is #{max_size}"
      end
    end

  end

end
