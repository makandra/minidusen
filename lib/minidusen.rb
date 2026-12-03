require 'active_support'
require 'active_record'
require 'edge_rider'

require 'minidusen/version'
require 'minidusen/util'
require 'minidusen/token'
require 'minidusen/parser'
require 'minidusen/query'
require 'minidusen/syntax'
require 'minidusen/filter'
require 'minidusen/active_record_ext'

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
  self.on_query_size_exceeded = :error

end
