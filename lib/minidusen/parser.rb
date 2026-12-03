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
        string = string.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
        string = remove_null_characters(string)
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
        tokens = array.map { |string|
          string.is_a?(String) or raise CannotParse, "Cannot parse an array of #{string.class}"
          Token.new(:field => 'text', :value => remove_null_characters(string))
        }
        Query.new(tokens)
      end

      # PostgreSQL can't store or compare strings with null characters and raises an error.
      def remove_null_characters(string)
        string.delete("\0")
      end

    end

  end
end
