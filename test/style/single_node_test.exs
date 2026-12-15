# Copyright 2024 Adobe. All rights reserved.
# This file is licensed to you under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License. You may obtain a copy
# of the License at http://www.apache.org/licenses/LICENSE-2.0

# Unless required by applicable law or agreed to in writing, software distributed under
# the License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR REPRESENTATIONS
# OF ANY KIND, either express or implied. See the License for the specific language
# governing permissions and limitations under the License.

defmodule Styler.Style.SingleNodeTest do
  use Styler.StyleCase, async: true

  describe "assert/refute" do
    test "negation" do
      assert_style "assert x != nil", "assert x"
      assert_style "assert !!x", "assert x"
      assert_style "assert !x", "refute x"
      assert_style "assert not x", "refute x"
      assert_style "assert !is_nil(x)", "assert x"
      assert_style "assert x not in y", "refute x in y"

      assert_style "assert nil == nil", "assert nil == nil"
      assert_style "assert nil != nil", "assert nil"

      assert_style "refute x != y", "assert x == y"
      assert_style "refute x !== y", "assert x === y"
      assert_style "refute x != nil", "assert x == nil"
      assert_style "refute !x", "assert x"
      assert_style "refute not x", "assert x"
      assert_style "refute x not in y", "assert x in y"

      assert_style "assert x == nil"
      assert_style "assert is_nil(x)"
      assert_style "refute x"
    end

    test "Enum.member? -> in" do
      assert_style "assert Enum.member?(enum, x)", "assert x in enum"
      assert_style "refute Enum.member?(enum, x)", "refute x in enum"
      assert_style "assert not Enum.member?(enum, x)", "refute x in enum"
      assert_style "refute not Enum.member?(enum, x)", "assert x in enum"
    end

    test "Enum.find -> any?" do
      assert_style "assert Enum.find(x, y)", "assert Enum.any?(x, y)"
      assert_style "refute Enum.find(x, y)", "refute Enum.any?(x, y)"
    end

    test "Enum.any?(x, & &1 == y) -> y in x" do
      assert_style "assert Enum.any?(x, y)"
      assert_style "assert Enum.any?(x, &(&1.x == y))"
      assert_style "assert Enum.any?(x, &(&1 != y))"
      assert_style "assert Enum.any?(y, & &1 == x)", "assert x in y"
      assert_style "assert Enum.any?(y, fn q -> q == x end)", "assert x in y"
      assert_style "assert Enum.find(y, & &1 == x)", "assert x in y"
      assert_style "assert Enum.find(y, fn q -> q == x end)", "assert x in y"
    end

    test "boolean comparisons" do
      assert_style "assert x < y"
      assert_style "assert x <= y"
      assert_style "assert x > y"
      assert_style "assert x >= y"
      assert_style "refute x < y", "assert x >= y"
      assert_style "refute x <= y", "assert x > y"
      assert_style "refute x > y", "assert x <= y"
      assert_style "refute x >= y", "assert x < y"
    end

    test "negated comparisons" do
      assert_style "not (x == y)", "x != y"
      assert_style "!(x == y)", "x != y"
      assert_style "x != y"
    end
  end

  test "string sigil rewrites" do
    assert_style ~s|""|
    assert_style ~S|"\""|
    assert_style ~S|"\"\""|
    assert_style ~S|"\"\"\""|
    assert_style ~S|"\"\"\"\""|, ~s|~s("""")|
    # choose closing delimiter wisely, based on what has the least conflicts, in the styliest order
    assert_style ~S/"\"\"\"\" )"/, ~s/~s{"""" )}/
    assert_style ~S/"\"\"\"\" })"/, ~s/~s|"""" })|/
    assert_style ~S/"\"\"\"\" |})"/, ~s/~s["""" |})]/
    assert_style ~S/"\"\"\"\" ]|})"/, ~s/~s'"""" ]|})'/
    assert_style ~S/"\"\"\"\" ']|})"/, ~s/~s<"""" ']|})>/
    assert_style ~S/"\"\"\"\" >']|})"/, ~s|~s/"""" >']\|})/|
    assert_style ~s/"\\"\\"\\"\\" \/>']|})"/, ~s|~s("""" />']\|}\\))|
  end

  describe "{Keyword/Map}.merge/2 of a single key => *.put/3" do
    test "in a pipe" do
      for module <- ~w(Map Keyword) do
        assert_style("foo |> #{module}.merge(%{one_key: :bar}) |> bop()", "foo |> #{module}.put(:one_key, :bar) |> bop()")
        assert_style("foo |> #{module}.merge([one_key: :bar]) |> bop()", "foo |> #{module}.put(:one_key, :bar) |> bop()")
        assert_style("foo |> #{module}.merge(one_key: :bar) |> bop()", "foo |> #{module}.put(:one_key, :bar) |> bop()")

        assert_style("#{module}.merge(foo, %{one_key: :bar})", "#{module}.put(foo, :one_key, :bar)")
        assert_style("#{module}.merge(foo, [one_key: :bar])", "#{module}.put(foo, :one_key, :bar)")
        assert_style("#{module}.merge(foo, one_key: :bar)", "#{module}.put(foo, :one_key, :bar)")
      end
    end

    test "normal call" do
      for module <- ~w(Map Keyword) do
        assert_style("#{module}.merge(foo, %{one_key: :bar})", "#{module}.put(foo, :one_key, :bar)")
        assert_style("#{module}.merge(foo, one_key: :bar)", "#{module}.put(foo, :one_key, :bar)")
        # # doesn't rewrite if there's a custom merge strategy
        assert_style("#{module}.merge(foo, %{one_key: :bar}, custom_merge_strategy)")
        # # doesn't rewrite if > 1 key
        assert_style("#{module}.merge(foo, %{a: :b, c: :d})")
      end
    end
  end

  test "{Map/Keyword}.drop with a single key" do
    for module <- ~w(Map Keyword) do
      for singular <- ~w(:key key %{} [] 1 "key") do
        assert_style("#{module}.drop(foo, [#{singular}])", "#{module}.delete(foo, #{singular})")
        assert_style("foo |> #{module}.drop([#{singular}]) |> bar()", "foo |> #{module}.delete(#{singular}) |> bar()")
      end

      assert "#{module}.drop(foo, [])"
      assert "foo |> #{module}.drop([]) |> bar()"

      for plurality <- ["[]", "[a, b]", "[a | b]", "some_list"] do
        assert_style("#{module}.drop(foo, #{plurality})")
        assert_style("foo |> #{module}.drop(#{plurality}) |> bar()")
      end
    end
  end

  describe "DateTime / Calendar module rewrites" do
    test "Timex.now/0 => DateTime.utc_now/0" do
      assert_style("Timex.now()", "DateTime.utc_now()")
      assert_style("Timex.now() |> foo() |> bar()", "DateTime.utc_now() |> foo() |> bar()")
    end

    test "leaves Timex.now/1 alone" do
      assert_style("Timex.now(tz)")
      assert_style("timezone |> Timex.now() |> foo()")
    end

    test "DateTime.shift shrinks durations" do
      assert_style "DateTime.shift(dt, second: @valid_days * 24 * 60 * 60)", "DateTime.shift(dt, day: @valid_days)"
      assert_style "DateTime.shift(dt, second: @valid_days * 60 * 60 * 24)", "DateTime.shift(dt, day: @valid_days)"
      assert_style "DateTime.shift(dt, second: 24 * 60 * 60 * @valid_days)", "DateTime.shift(dt, day: @valid_days)"
      assert_style "DateTime.shift(dt, second: 60 * 60 * 24 * @valid_days)", "DateTime.shift(dt, day: @valid_days)"

      assert_style "DateTime.shift(dt, second: 24 * 60 * 60 * 2 * @valid_days)",
                   "DateTime.shift(dt, day: 2 * @valid_days)"

      assert_style "DateTime.shift(dt, second: @valid_days * 24 * 60 * 60 * 2)",
                   "DateTime.shift(dt, day: @valid_days * 2)"

      assert_style "DateTime.shift(dt, second: 2 * @valid_days * 24 * 60 * 60)",
                   "DateTime.shift(dt, day: @valid_days * 2)"

      assert_style "DateTime.shift(dt, second: 24 * 60 * 60 * @valid_days * 2)",
                   "DateTime.shift(dt, day: @valid_days * 2)"

      assert_style "DateTime.shift(dt, second: 24 + 60 + 60 + @valid_days)"
      assert_style "DateTime.shift(dt, day: 7)", "DateTime.shift(dt, week: 1)"
      assert_style "DateTime.shift(dt, second: 3600)", "DateTime.shift(dt, hour: 1)"
      assert_style "DateTime.shift(dt, second: 120)", "DateTime.shift(dt, minute: 2)"
      assert_style "DateTime.shift(dt, hours: 24 * 1, seconds: 240)", "DateTime.shift(dt, day: 1, minute: 4)"
      assert_style "DateTime.shift(dt, [second: 3600], MyCalendar)", "DateTime.shift(dt, [hour: 1], MyCalendar)"

      assert_style "a |> DateTime.shift([second: 3600], MyCalendar) |> b()",
                   "a |> DateTime.shift([hour: 1], MyCalendar) |> b()"

      assert_style "a |> DateTime.shift(second: 3600) |> b()", "a |> DateTime.shift(hour: 1) |> b()"

      assert_style "DateTime.shift(dt, second: -3600 * 2)", "DateTime.shift(dt, hour: -2)"
      assert_style "@tag foo: DateTime.shift(DateTime.utc_now(), second: -30 * @day_in_seconds)"

      assert_style "DateTime.shift(second: 10_000_000)"
      assert_style "DateTime.shift(second: 10_000_000 * x * y)"
    end

    test "{DateTime,NaiveDateTime,Time,Date}.compare to {DateTime,NaiveDateTime,Time,Date}.before?" do
      assert_style("DateTime.compare(foo, bar) == :lt", "DateTime.before?(foo, bar)")
      assert_style("NaiveDateTime.compare(foo, bar) == :lt", "NaiveDateTime.before?(foo, bar)")
      assert_style("Time.compare(foo, bar) == :lt", "Time.before?(foo, bar)")
      assert_style("Date.compare(foo, bar) == :lt", "Date.before?(foo, bar)")
    end

    test "{DateTime,NaiveDateTime,Time,Date}.compare to {DateTime,NaiveDateTime,Time,Date}.after?" do
      assert_style("DateTime.compare(foo, bar) == :gt", "DateTime.after?(foo, bar)")
      assert_style("NaiveDateTime.compare(foo, bar) == :gt", "NaiveDateTime.after?(foo, bar)")
      assert_style("Time.compare(foo, bar) == :gt", "Time.after?(foo, bar)")
      assert_style("Time.compare(foo, bar) == :gt", "Time.after?(foo, bar)")
    end
  end

  describe "def / defp" do
    test "0-arity functions have parens removed" do
      assert_style("def foo(), do: :ok", "def foo, do: :ok")
      assert_style("defp foo(), do: :ok", "defp foo, do: :ok")

      assert_style(
        """
        def foo() do
        :ok
        end
        """,
        """
        def foo do
          :ok
        end
        """
      )

      assert_style(
        """
        defp foo() do
        :ok
        end
        """,
        """
        defp foo do
          :ok
        end
        """
      )

      # Regression: be wary of invocations with extra parens from metaprogramming
      assert_style("def metaprogramming(foo)(), do: bar")
    end

    test "prefers implicit try" do
      for def_style <- ~w(def defp) do
        assert_style(
          """
          #{def_style} foo() do
            try do
              :ok
            rescue
              exception -> :excepted
            catch
              :a_throw -> :thrown
            else
              i_forgot -> i_forgot.this_could_happen
            after
              :done
            end
          end
          """,
          """
          #{def_style} foo do
            :ok
          rescue
            exception -> :excepted
          catch
            :a_throw -> :thrown
          else
            i_forgot -> i_forgot.this_could_happen
          after
            :done
          end
          """
        )
      end
    end

    test "doesnt rewrite when there are other things in the body" do
      assert_style("""
      def foo do
        try do
          :ok
        rescue
          exception -> :excepted
        end

        :after_try
      end
      """)
    end
  end

  describe "RHS pattern matching" do
    test "left arrows" do
      assert_style("with {:ok, result = %{}} <- foo, do: result", "with {:ok, %{} = result} <- foo, do: result")
      assert_style("for map = %{} <- maps, do: map[:key]", "for %{} = map <- maps, do: map[:key]")
    end

    test "case statements" do
      assert_style(
        """
        case foo do
          bar = %{baz: baz? = true} -> :baz?
          opts = [[a = %{}] | _] -> a
        end
        """,
        """
        case foo do
          %{baz: true = baz?} = bar -> :baz?
          [[%{} = a] | _] = opts -> a
        end
        """
      )
    end

    test "regression: ignores unquoted cases" do
      assert_style("case foo, do: unquote(quoted)")
    end

    test "removes a double-var assignment when one var is _" do
      assert_style("def foo(_ = bar), do: bar", "def foo(bar), do: bar")
      assert_style("def foo(bar = _), do: bar", "def foo(bar), do: bar")

      assert_style(
        """
        case foo do
          bar = _ -> :ok
          _ -> :error
        end
        """,
        """
        case foo do
          bar -> :ok
          _ -> :error
        end
        """
      )

      assert_style(
        """
        case foo do
          _ = bar -> :ok
          _ = second_clause_to_maintain_case -> :ok
        end
        """,
        """
        case foo do
          bar -> :ok
          second_clause_to_maintain_case -> :ok
        end
        """
      )
    end

    test "leaves a double-var assignment unchanged" do
      assert_style("def foo(%{key: val} = bar = baz), do: {val, bar, baz}")
    end

    test "defs" do
      assert_style(
        "def foo(bar = %{baz: baz? = true}, opts = [[a = %{}] | _]), do: :ok",
        "def foo(%{baz: true = baz?} = bar, [[%{} = a] | _] = opts), do: :ok"
      )
    end

    test "anonymous functions" do
      assert_style(
        "fn bar = %{baz: baz? = true}, opts = [[a = %{}] | _] -> :ok end",
        "fn %{baz: true = baz?} = bar, [[%{} = a] | _] = opts -> :ok end"
      )
    end

    test "leaves those poor case statements alone!" do
      assert_style("""
      cond do
        foo = Repo.get(Bar, 1) -> foo
        x == y -> :kaboom?
        true -> :else
      end
      """)
    end

    test "with statements" do
      assert_style(
        """
        with ok = :ok <- foo, :ok <- yeehaw() do
          ok
        else
          error = :error -> error
          other -> other
        end
        """,
        """
        with :ok = ok <- foo, :ok <- yeehaw() do
          ok
        else
          :error = error -> error
          other -> other
        end
        """
      )
    end
  end

  describe "numbers" do
    test "styles floats and integers with >4 digits" do
      assert_style("10000", "10_000")
      assert_style("1_0_0_0_0", "10_000")
      assert_style("-543213", "-543_213")
      assert_style("123456789", "123_456_789")
      assert_style("55333.22", "55_333.22")
      assert_style("-123456728.0001", "-123_456_728.0001")
    end

    test "stays away from small numbers, strings and science" do
      assert_style("1234")
      assert_style("9999")
      assert_style(~s|"10000"|)
      assert_style("0xFFFF")
      assert_style("0x123456")
      assert_style("0b1111_1111_1111_1111")
      assert_style("0o777_7777")
    end
  end

  describe "Enum.into and $collectable.new" do
    test "into an empty map" do
      assert_style("Enum.into(a, %{})", "Map.new(a)")
      assert_style("Enum.into(a, %{}, mapper)", "Map.new(a, mapper)")
    end

    test "into a list" do
      assert_style("Enum.into(a, [])", "Enum.to_list(a)")
      assert_style("Enum.into(a, [], mapper)", "Enum.map(a, mapper)")
      assert_style("a |> Enum.into([]) |> bar()", "a |> Enum.to_list() |> bar()")
      assert_style("a |> Enum.into([], mapper) |> bar()", "a |> Enum.map(mapper) |> bar()")
    end

    test "into a collectable" do
      assert_style("Enum.into(a, foo)")
      assert_style("Enum.into(a, foo, mapper)")

      for collectable <- ~W(Map Keyword MapSet), new = "#{collectable}.new" do
        assert_style("Enum.into(a, #{new})", "#{new}(a)")
        assert_style("Enum.into(a, #{new}, mapper)", "#{new}(a, mapper)")
      end
    end
  end

  describe "Enum.reverse/1 and ++" do
    test "optimizes into `Enum.reverse/2`" do
      assert_style("Enum.reverse(foo) ++ bar", "Enum.reverse(foo, bar)")
      assert_style("Enum.reverse(foo, bar) ++ bar")
    end
  end

  describe "to_timeout" do
    test "to next unit" do
      facts = [
        {1000, :millisecond, :second},
        {60, :second, :minute},
        {60, :minute, :hour},
        {24, :hour, :day},
        {7, :day, :week}
      ]

      for {n, unit, next} <- facts do
        assert_style "to_timeout(#{unit}: #{n} * m)", "to_timeout(#{next}: m)"
        assert_style "to_timeout(#{unit}: m * #{n})", "to_timeout(#{next}: m)"
        assert_style "to_timeout(#{unit}: #{n})", "to_timeout(#{next}: 1)"
      end

      assert_style "to_timeout(second: 60 * 60)", "to_timeout(hour: 1)"
    end

    test "plurals and multiples oh my" do
      assert_style "to_timeout(hours: 24 * 1, seconds: 60 * 4)", "to_timeout(day: 1, minute: 4)"
      # nb: this'll raise an argument error after styling.
      assert_style "to_timeout(minute: 60, hours: 3)", "to_timeout(hour: 1, hour: 3)"
    end

    test "doesnt mess with non-integers" do
      assert_style "to_timeout(hour: n * m)"
      assert_style "to_timeout(whatever)"
    end
  end

  describe "named function captures" do
    test "rewrites local and remote forwarding captures" do
      assert_style "Enum.map(items, &transform(&1))", "Enum.map(items, &transform/1)"
      assert_style "Enum.map(items, &Map.from_struct(&1))", "Enum.map(items, &Map.from_struct/1)"
      assert_style "Enum.reduce(sets, &MapSet.union(&1, &2))", "Enum.reduce(sets, &MapSet.union/2)"
      assert_style "&combine(&1, &2, &3)", "&combine/3"
      assert_style "&valid?(&1)", "&valid?/1"
      assert_style "&fetch!(&1)", "&fetch!/1"
      assert_style "&is_nil(&1)", "&is_nil/1"
      assert_style "&String.starts_with?(&1, &2)", "&String.starts_with?/2"
    end

    test "handles static module expressions" do
      assert_style "&__MODULE__.transform(&1)", "&__MODULE__.transform/1"
      assert_style "&__MODULE__.Nested.transform(&1)", "&__MODULE__.Nested.transform/1"
      assert_style "&@backend.transform(&1)", "&@backend.transform/1"
      assert_style "&:erlang.atom_to_binary(&1)", "&:erlang.atom_to_binary/1"
    end

    test "handles parenthesized and multi-line captures" do
      assert_style "&(transform(&1))", "&transform/1"

      assert_style(
        """
        Enum.map(items, &SomeModule.transform(
          &1
        ))
        """,
        "Enum.map(items, &SomeModule.transform/1)"
      )
    end

    test "leaves existing named captures unchanged" do
      assert_style "&transform/1"
      assert_style "&Map.from_struct/1"
      assert_style "&Timex.now/1"
      assert_style "&Timex.now/0"
      assert_style "&Timex.now(&1)", "&Timex.now/1"
    end

    test "does not confuse division expressions with named captures" do
      assert_style "&(&1 / Timex.now())", "&(&1 / DateTime.utc_now())"
    end

    test "uses named captures after pipe normalization" do
      assert_style "&(&1 |> transform())", "&transform/1"
    end

    test "preserves larger expressions and bound, reordered, repeated or transformed arguments" do
      assert_style "&Repo.reload!(&1).index"
      assert_style "&Map.put(&1, :key, &2)"
      assert_style "&combine(&2, &1)"
      assert_style "&combine(&1, &1)"
      assert_style "&transform(&2)"
      assert_style "&transform(&1 + 1)"
      assert_style "&{&1, &2}"
      assert_style "&(&1 + &2)"
      assert_style "&Kernel.+(&1, &2)"
      assert_style "&transform(Map.get(&1, :id))"
      assert_style "&unquote(&1)"
    end

    test "leaves anonymous functions and dynamic module expressions unchanged" do
      assert_style "&callback.(&1)"
      assert_style "&get_module().transform(&1)"
      assert_style "&module.transform(&1)"
      assert_style "fn value -> transform(value) end"
    end

    test "preserves surrounding comments" do
      assert_style(
        """
        # Transform each item.
        Enum.map(items, &transform(&1)) # Keep this explanation.
        """,
        """
        # Transform each item.
        # Keep this explanation.
        Enum.map(items, &transform/1)
        """
      )
    end

    test "preserves comments inside multi-line captures" do
      assert_style(
        """
        Enum.map(items, &SomeModule.transform(
          # Keep this explanation.
          &1
        ))
        """,
        """
        # Keep this explanation.
        Enum.map(items, &SomeModule.transform/1)
        """
      )
    end

    test "leaves capture examples in strings and comments unchanged" do
      assert_style ~s|"&transform(&1)"|

      assert_style """
      # &transform(&1)
      :ok
      """
    end
  end
end
