module Minidusen
  class Parser

    class CannotParse < StandardError; end

    # A token is a word or a phrase in double quotes, optionally excluded by a leading minus.
    # Tokens are separated by whitespace. A phrase may contain whitespace, but its closing quote
    # must end the token. Otherwise the token is a word, which may contain any other character.
    TEXT_QUERY = /(-)?(?:"([^"]+)"(?=[[:space:]]|\z)|([^[:space:]]+))/

    # A field token is a field name of ASCII word characters, a colon and a value.
    # The value is a word or a phrase like in a text token. It must not be empty or begin with a colon.
    FIELD_QUERY = /(-)?(\w+):(?!:)(?:"([^"]+)"(?=[[:space:]]|\z)|([^[:space:]]+))/

    TOKEN_QUERY = /#{FIELD_QUERY}|#{TEXT_QUERY}/

    class << self

      def parse(object)
        case object
        when Query
          object
        when nil
          # E.g. a missing query param. Like a blank query, it filters nothing.
          Query.new
        when String
          parse_string(object)
        when Array
          parse_array(object)
        else
          raise CannotParse, "Cannot parse #{object.inspect}"
        end
      end

      private

      def parse_string(string)
        string = clean(string)
        string = limit_size([string]).join
        field_tokens = []
        text_tokens = []
        string.scan(TOKEN_QUERY) do
          if $2
            field_tokens << Token.new(:field => $2, :value => "#{$3}#{$4}", :exclude => !$1.nil?, :phrase => !$3.nil?)
          else
            text_tokens << Token.new(:field => 'text', :value => "#{$6}#{$7}", :exclude => !$5.nil?, :phrase => !$6.nil?)
          end
        end
        # Field tokens come first, because they usually filter the most at little cost
        Query.new(field_tokens + text_tokens)
      end

      def parse_array(array)
        strings = array.map { |string|
          string.is_a?(String) or raise CannotParse, "Cannot parse an array of #{string.class}"
          clean(string)
        }
        # An empty string would add a condition that matches everything, without counting towards the size
        strings = strings.reject(&:empty?)
        tokens = limit_size(strings).map { |string|
          Token.new(:field => 'text', :value => string)
        }
        Query.new(tokens)
      end

      # The strings of a query count together, as if separated by spaces like the words of a query string.
      # Truncating keeps the strings that fit, cuts the first string that doesn't fit and drops the rest.
      def limit_size(strings)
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

      # Removes invalid bytes and null characters, which would raise an error in Ruby or in the database
      def clean(string)
        string = string.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
        string.delete("\0")
      end

    end

  end
end
