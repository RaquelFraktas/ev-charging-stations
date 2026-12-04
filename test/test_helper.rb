ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end

# Replaces HttpJson.post/get for the duration of a block. No network in tests.
module FakeHttp
  def with_fake_http(post: nil, get: nil)
    originals = { post: HttpJson.method(:post), get: HttpJson.method(:get) }
    HttpJson.define_singleton_method(:post) { |url, **kw| post ? post.call(url, **kw) : raise("unexpected POST #{url}") }
    HttpJson.define_singleton_method(:get) { |url, **kw| get ? get.call(url, **kw) : raise("unexpected GET #{url}") }
    yield
  ensure
    HttpJson.define_singleton_method(:post, originals[:post])
    HttpJson.define_singleton_method(:get, originals[:get])
  end
end

ActiveSupport::TestCase.include(FakeHttp)
ActionDispatch::IntegrationTest.include(FakeHttp)
