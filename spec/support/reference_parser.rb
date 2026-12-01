# The parser implementation of Minidusen 1.0.1, kept as a reference for differential tests.
#
# It removes one token after the other with String#sub!, which takes time quadratic in the
# query length. Do not use it outside of specs.
module ReferenceParser

  TEXT_QUERY = /(?:(-)?"([^"]+)"|(-)?(\S+))/
  FIELD_QUERY = /(?:\s|^|(-))(\w+):(?!:)#{TEXT_QUERY}/

  class << self

    def parse(object)
      case object
      when Minidusen::Query
        object
      when String
        parse_string(object)
      when Array
        parse_array(object)
      else
        raise Minidusen::Parser::CannotParse, "Cannot parse #{object.inspect}"
      end
    end

    private

    def parse_string(string)
      string = string.dup # we are going to delete substrings in-place
      string = string.encode('UTF-8', invalid: :replace, undef: :replace, replace: '')
      query = Minidusen::Query.new
      extract_field_query_tokens(string, query)
      extract_text_query_tokens(string, query)
      query
    end

    def parse_array(array)
      tokens = array.map { |string|
        string.is_a?(String) or raise Minidusen::Parser::CannotParse, "Cannot parse an array of #{string.class}"
        Minidusen::Token.new(:field => 'text', :value => string)
      }
      Minidusen::Query.new(tokens)
    end

    def extract_text_query_tokens(query_string, query)
      while query_string.sub!(TEXT_QUERY, '')
        phrase = !$2.nil?
        value = "#{$2}#{$4}"
        exclude = "#{$1}#{$3}" == "-"
        options = { :field => 'text', :value => value, :exclude => exclude, :phrase => phrase }
        query << Minidusen::Token.new(options)
      end
    end

    def extract_field_query_tokens(query_string, query)
      while query_string.sub!(FIELD_QUERY, '')
        field = $2
        phrase = !$4.nil?
        value = "#{$4}#{$6}"
        exclude = "#{$1}" == "-"
        options = { :field => field, :value => value, :exclude => exclude, :phrase => phrase }
        query << Minidusen::Token.new(options)
      end
    end

  end

end
