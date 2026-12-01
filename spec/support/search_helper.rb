module SearchHelper

  # Searches the spec models with the given query and loads the matching records
  def search_all_models(query)
    [
      UserFilter.new.filter(User.all, query).to_a,
      RecipeFilter.new.filter(Recipe.all, query).to_a,
    ]
  end

end

RSpec.configure do |config|
  config.include SearchHelper
end
