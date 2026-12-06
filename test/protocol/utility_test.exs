defmodule BACnet.Test.Protocol.UtilityTest do
  alias BACnet.Protocol.Utility

  use ExUnit.Case, async: true

  @moduletag :protocol_utility

  doctest Utility

  test "accepts named property reference identifiers" do
    assert Utility.valid_property_reference_identifier?(:present_value)
    assert Utility.valid_property_reference_identifier?(:max_bvlc_length_accepted)
  end

  test "accepts unsigned 32-bit property reference identifiers" do
    assert Utility.valid_property_reference_identifier?(0)
    assert Utility.valid_property_reference_identifier?(512)
    assert Utility.valid_property_reference_identifier?(4_294_967_295)
  end

  test "rejects property reference selectors by name and number" do
    refute Utility.valid_property_reference_identifier?(:all)
    refute Utility.valid_property_reference_identifier?(:optional)
    refute Utility.valid_property_reference_identifier?(:required)
    refute Utility.valid_property_reference_identifier?(8)
    refute Utility.valid_property_reference_identifier?(80)
    refute Utility.valid_property_reference_identifier?(105)
  end

  test "rejects unknown names and values outside the property identifier type" do
    refute Utility.valid_property_reference_identifier?(:unknown_property)
    refute Utility.valid_property_reference_identifier?(-1)
    refute Utility.valid_property_reference_identifier?(4_294_967_296)
    refute Utility.valid_property_reference_identifier?(85.0)
    refute Utility.valid_property_reference_identifier?("present_value")
  end

  # Callers in lib expand this macro while the project compiles, before
  # coverage instrumentation, so those calls stay at 0%. Compiling a caller
  # during the test is what executes the macro body under coverage.
  test "pattern_extract_tags is covered when a caller is compiled during the test" do
    module = Module.concat(__MODULE__, "Probe#{System.unique_integer([:positive])}")

    [{^module, _bin}] =
      Code.compile_string("""
      defmodule #{inspect(module)} do
        import BACnet.Protocol.Utility

        def required(tags) do
          pattern_extract_tags(tags, {:unsigned_integer, _value}, :unsigned_integer, false)
        end

        def optional(tags) do
          pattern_extract_tags(tags, {:unsigned_integer, _value}, :unsigned_integer, true)
        end

        def raw(tags) do
          pattern_extract_tags(tags, {:unsigned_integer, _value}, nil, false)
        end

        def transformed(tags) do
          pattern_extract_tags(tags, {:unsigned_integer, _value}, fn {:unsigned_integer, value} ->
            {:ok, value}
          end, false)
        end

        def dynamic(tags, transform, optional) do
          pattern_extract_tags(tags, {:unsigned_integer, _value}, transform, optional)
        end
      end
      """)

    assert {:ok, 7, []} = module.required([{:unsigned_integer, 7}])
    assert {:error, :missing_pattern} = module.required([])
    assert {:ok, nil, []} = module.optional([])
    assert {:ok, {:unsigned_integer, 7}, []} = module.raw([{:unsigned_integer, 7}])
    assert {:ok, 7, []} = module.transformed([{:unsigned_integer, 7}])

    assert {:ok, 7, []} =
             module.dynamic(
               [{:unsigned_integer, 7}],
               fn {:unsigned_integer, value} -> {:ok, value} end,
               false
             )
  end
end
