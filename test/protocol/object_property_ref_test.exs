defmodule BACnet.Protocol.ObjectPropertyRefTest do
  alias BACnet.Protocol.ObjectIdentifier
  alias BACnet.Protocol.ObjectPropertyRef

  use ExUnit.Case, async: true

  @moduletag :protocol_data_structures

  doctest ObjectPropertyRef

  test "decode ref" do
    assert {:ok,
            {%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: nil
             }, []}} =
             ObjectPropertyRef.parse(
               tagged: {0, <<0, 0, 0, 24>>, 4},
               tagged: {1, <<0>>, 1}
             )
  end

  test "decode ref with array index" do
    assert {:ok,
            {%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: 250
             }, []}} =
             ObjectPropertyRef.parse(
               tagged: {0, <<0, 0, 0, 24>>, 4},
               tagged: {1, <<0>>, 1},
               tagged: {2, <<250>>, 1}
             )
  end

  test "decode ref unknown property" do
    assert {:ok,
            {%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: 520,
               property_array_index: nil
             }, []}} =
             ObjectPropertyRef.parse(
               tagged: {0, <<0, 0, 0, 24>>, 4},
               tagged: {1, <<520::size(16)>>, 2}
             )
  end

  test "decode invalid ref missing pattern" do
    assert {:error, :invalid_tags} = ObjectPropertyRef.parse(tagged: {0, <<0, 0, 0, 24>>, 4})
  end

  test "decode invalid ref invalid tag" do
    assert {:error, :invalid_data} = ObjectPropertyRef.parse(tagged: {0, <<>>, 1})
  end

  test "encode ref" do
    assert {:ok,
            [
              tagged: {0, <<0, 0, 0, 24>>, 4},
              tagged: {1, <<0>>, 1}
            ]} =
             ObjectPropertyRef.encode(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: nil
             })
  end

  test "encode ref with array index" do
    assert {:ok,
            [
              tagged: {0, <<0, 0, 0, 24>>, 4},
              tagged: {1, <<0>>, 1},
              tagged: {2, <<250>>, 1}
            ]} =
             ObjectPropertyRef.encode(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: 250
             })
  end

  test "encode ref unknown property" do
    assert {:ok,
            [
              tagged: {0, <<0, 0, 0, 24>>, 4},
              tagged: {1, <<520::size(16)>>, 2}
            ]} =
             ObjectPropertyRef.encode(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: 520,
               property_array_index: nil
             })
  end

  test "encode invalid ref" do
    assert {:error, :invalid_value} =
             ObjectPropertyRef.encode(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: 5.0,
               property_array_index: nil
             })
  end

  test "decode ref rejects special property selectors" do
    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.parse(tagged: {0, <<0, 0, 0, 24>>, 4}, tagged: {1, <<8>>, 1})

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.parse(tagged: {0, <<0, 0, 0, 24>>, 4}, tagged: {1, <<80>>, 1})

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.parse(tagged: {0, <<0, 0, 0, 24>>, 4}, tagged: {1, <<105>>, 1})
  end

  test "decode ref rejects a property identifier above the maximum" do
    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.parse(
               tagged: {0, <<0, 0, 0, 24>>, 4},
               tagged: {1, <<4_294_967_296::size(40)>>, 5}
             )
  end

  test "encode ref rejects special property selectors by name" do
    ref = %ObjectPropertyRef{
      object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
      property_identifier: 0,
      property_array_index: nil
    }

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: :all})

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: :required})

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: :optional})
  end

  test "encode ref rejects special property selectors by number" do
    ref = %ObjectPropertyRef{
      object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
      property_identifier: 0,
      property_array_index: nil
    }

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: 8})

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: 80})

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: 105})
  end

  test "encode ref rejects a property identifier above the maximum" do
    ref = %ObjectPropertyRef{
      object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
      property_identifier: 0,
      property_array_index: nil
    }

    assert {:error, :invalid_property_identifier} =
             ObjectPropertyRef.encode(%{ref | property_identifier: 4_294_967_296})
  end

  test "ref accepts the maximum property identifier" do
    ref = %ObjectPropertyRef{
      object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
      property_identifier: 4_294_967_295,
      property_array_index: nil
    }

    assert ObjectPropertyRef.valid?(ref)
    assert {:ok, tags} = ObjectPropertyRef.encode(ref)
    assert {:ok, {^ref, []}} = ObjectPropertyRef.parse(tags)
  end

  test "ref accepts an extended standard property identifier" do
    ref = %ObjectPropertyRef{
      object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
      property_identifier: :max_bvlc_length_accepted,
      property_array_index: nil
    }

    numeric_ref = %{ref | property_identifier: 4_194_304}

    assert ObjectPropertyRef.valid?(ref)
    assert ObjectPropertyRef.valid?(numeric_ref)
    assert {:ok, tags} = ObjectPropertyRef.encode(ref)
    assert {:ok, ^tags} = ObjectPropertyRef.encode(numeric_ref)
    assert {:ok, {^ref, []}} = ObjectPropertyRef.parse(tags)
  end

  test "valid ref rejects special property selectors" do
    ref = %ObjectPropertyRef{
      object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
      property_identifier: 0,
      property_array_index: nil
    }

    refute ObjectPropertyRef.valid?(%{ref | property_identifier: :all})
    refute ObjectPropertyRef.valid?(%{ref | property_identifier: :required})
    refute ObjectPropertyRef.valid?(%{ref | property_identifier: :optional})
    refute ObjectPropertyRef.valid?(%{ref | property_identifier: 8})
    refute ObjectPropertyRef.valid?(%{ref | property_identifier: 80})
    refute ObjectPropertyRef.valid?(%{ref | property_identifier: 105})
  end

  test "valid ref" do
    assert true ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: nil
             })

    assert true ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: 250
             })

    assert true ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: 520,
               property_array_index: nil
             })
  end

  test "invalid ref" do
    assert false ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: :hello,
               property_identifier: :acked_transitions,
               property_array_index: nil
             })

    assert false ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :hello, instance: 24},
               property_identifier: :acked_transitions,
               property_array_index: nil
             })

    assert false ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: :hello,
               property_array_index: nil
             })

    assert false ==
             ObjectPropertyRef.valid?(%ObjectPropertyRef{
               object_identifier: %ObjectIdentifier{type: :analog_input, instance: 24},
               property_identifier: 520,
               property_array_index: :hello
             })
  end
end
