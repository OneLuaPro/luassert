local assert = require "luassert"

describe("Custom assertion names", function()
  local long_calls, short_calls

  before_each(function()
    long_calls, short_calls = 0, 0
    assert:register("assertion", "three_words_token", function(state, arguments)
      long_calls = long_calls + 1
      return arguments[1]
    end)
    assert:register("assertion", "words_token", function(state, arguments)
      short_calls = short_calls + 1
      return arguments[1]
    end)
  end)

  after_each(function()
    assert:unregister("assertion", "three_words_token")
    assert:unregister("assertion", "words_token")
  end)

  it("matches a three-word assertion without a registered suffix", function()
    assert:unregister("assertion", "words_token")

    assert.three_words_token(true)

    assert.equal(1, long_calls)
    assert.equal(0, short_calls)
  end)

  it("keeps the shorter assertion callable", function()
    assert.words_token(true)
    assert.is_words_token(true)

    assert.equal(0, long_calls)
    assert.equal(2, short_calls)
  end)

  it("prefers a three-word assertion over its registered suffix", function()
    assert.three_words_token(true)

    assert.equal(1, long_calls)
    assert.equal(0, short_calls)
  end)

  it("matches the longer assertion with chained modifiers", function()
    assert.is_three_words_token(true)
    assert.is.three_words_token(true)

    assert.equal(2, long_calls)
    assert.equal(0, short_calls)
  end)

  it("applies negation to the longer assertion", function()
    assert.is_not_three_words_token(false)
    assert.is.Not.three_words_token(false)
    assert.has_error(function()
      assert.is_not_three_words_token(true)
    end)

    assert.equal(3, long_calls)
    assert.equal(0, short_calls)
  end)

  it("needs no names registered in between", function()
    local calls = 0
    assert:register("assertion", "name_with_three_words_token", function(state, arguments)
      calls = calls + 1
      return arguments[1]
    end)
    finally(function()
      assert:unregister("assertion", "name_with_three_words_token")
    end)

    assert.name_with_three_words_token(true)
    assert.is_not_name_with_three_words_token(false)

    assert.equal(2, calls)
    assert.equal(0, long_calls)
    assert.equal(0, short_calls)
  end)

  it("can end with the name of a built-in assertion", function()
    assert:register("assertion", "valid_json_string", function(state, arguments)
      return arguments[1] == "{}"
    end)
    finally(function()
      assert:unregister("assertion", "valid_json_string")
    end)

    assert.is_valid_json_string("{}")
    assert.is_not.valid_json_string("{")
    assert.is_string("{")
  end)

  it("works for matchers too", function()
    local match = require "luassert.match"
    assert:register("matcher", "short_json_string", function()
      return function(value) return #value < 5 end
    end)
    finally(function()
      assert:unregister("matcher", "short_json_string")
    end)

    assert.is_true(match.is_short_json_string()("{}"))
    assert.is_false(match.is_not_short_json_string()("{}"))
  end)

  it("reports the unknown part of a name", function()
    assert.has_error(function() assert.is_no_such_string("") end,
      "luassert: unknown modifier/assertion: 'is_no_such'")
    assert.has_error(function() assert.is_no_such_name("") end,
      "luassert: unknown modifier/assertion: 'is_no_such_name'")
  end)
end)
