defmodule BACnet.Protocol.Services.Ack.ReadRangeAck do
  @moduledoc """
  The Read Range Acknowledgment is the response to a successful Read Range
  service request against a Trend Log, Event Log, or other log object.

  It returns a sequence of Log Records (or Event Log Records) along with
  metadata such as the first sequence number returned, whether more items
  exist beyond the response, and optional timestamps. This service is the
  primary way clients retrieve historical trend or event data from BACnet
  devices.
  """

  alias BACnet.Protocol.APDU.ComplexACK
  alias BACnet.Protocol.ApplicationTags
  alias BACnet.Protocol.Constants
  alias BACnet.Protocol.ObjectIdentifier
  alias BACnet.Protocol.ResultFlags

  import BACnet.Protocol.Utility, only: [pattern_extract_tags: 4]
  require Constants

  @typedoc """
  Response payload for a successful Read Range.

  Returns the object/property read, result flags (first/last/more items), the number of items returned,
  the item data encodings, and for sequenced logs the first sequence number of the window.
  """
  @type t :: %__MODULE__{
          object_identifier: ObjectIdentifier.t(),
          property_identifier: Constants.property_identifier() | non_neg_integer(),
          property_array_index: pos_integer() | nil,
          result_flags: ResultFlags.t(),
          item_count: non_neg_integer(),
          item_data: [ApplicationTags.Encoding.t()],
          first_sequence_number: ApplicationTags.unsigned32() | nil
        }

  @fields [
    :object_identifier,
    :property_identifier,
    :property_array_index,
    :result_flags,
    :item_count,
    :item_data,
    :first_sequence_number
  ]
  @enforce_keys @fields
  defstruct @fields

  @service_name Constants.macro_assert_name(
                  :confirmed_service_choice,
                  :read_range
                )

  @disallowed_properties [:all, :required, :optional]
  @disallowed_property_ids Enum.map(
                             @disallowed_properties,
                             &Constants.by_name!(:property_identifier, &1)
                           )
  @log_buffer Constants.macro_by_name(:property_identifier, :log_buffer)

  @doc """
  Converts a received `BACnet.Protocol.APDU.ComplexACK` APDU into a struct.
  """
  @spec from_apdu(ComplexACK.t()) :: {:ok, t()} | {:error, term()}
  def from_apdu(%ComplexACK{service: @service_name} = ack) do
    with {:ok, obj, rest} <-
           pattern_extract_tags(
             ack.payload,
             {:tagged, {0, _t, _l}},
             :object_identifier,
             false
           ),
         {:ok, property, rest} <-
           pattern_extract_tags(rest, {:tagged, {1, _t, _l}}, :enumerated, false),
         property_atom = Constants.by_value(:property_identifier, property, property),
         :ok <-
           (if property in @disallowed_property_ids do
              {:error, :invalid_property_identifier}
            else
              :ok
            end),
         {:ok, array_index, rest} <-
           pattern_extract_tags(rest, {:tagged, {2, _t, _l}}, :unsigned_integer, true),
         nil <- if(array_index == 0, do: {:error, :invalid_array_index}),
         {:ok, result_flags, rest} <-
           pattern_extract_tags(rest, {:tagged, {3, _t, _l}}, :bitstring, false),
         {:ok, {first, last, more}} <-
           if(tuple_size(result_flags) == 3,
             do: {:ok, result_flags},
             else: {:error, :invalid_result_flags}
           ),
         {:ok, item_count, rest} <-
           pattern_extract_tags(rest, {:tagged, {4, _t, _l}}, :unsigned_integer, false),
         {:ok, {:constructed, {5, item_data, _len}}, rest} <-
           pattern_extract_tags(rest, {:constructed, {5, _t, _l}}, nil, false),
         item_tags = List.wrap(item_data),
         {:ok, first_seq_num, _rest} <-
           pattern_extract_tags(rest, {:tagged, {6, _t, _l}}, :unsigned_integer, true),
         :ok <-
           if(
             first_seq_num == nil or
               (item_count > 0 and ApplicationTags.valid_uint?(first_seq_num, 32)),
             do: :ok,
             else: {:error, :invalid_first_sequence_number_value}
           ),
         :ok <- validate_item_count(item_count, item_tags, obj, property) do
      struc = %__MODULE__{
        object_identifier: obj,
        property_identifier: property_atom,
        property_array_index: array_index,
        result_flags: %ResultFlags{
          first_item: first,
          last_item: last,
          more_items: more
        },
        item_count: item_count,
        item_data: Enum.map(item_tags, &ApplicationTags.Encoding.create!/1),
        first_sequence_number: first_seq_num
      }

      {:ok, struc}
    else
      {:error, :missing_pattern} -> {:error, :invalid_service_ack}
      {:error, _err} = err -> err
    end
  end

  def from_apdu(_ack) do
    {:error, :invalid_service_ack}
  end

  @doc """
  Constructs a `BACnet.Protocol.APDU.ComplexACK` APDU from a
  `BACnet.Protocol.Services.Ack.ReadRangeAck` struct.
  """
  @spec to_apdu(t(), 0..255) :: {:ok, ComplexACK.t()} | {:error, term()}
  def to_apdu(ack, invoke_id \\ 0)

  def to_apdu(%__MODULE__{} = ack, invoke_id) when invoke_id in 0..255 do
    with :ok <-
           (if ack.property_identifier in @disallowed_properties or
                 ack.property_identifier in @disallowed_property_ids do
              {:error, :invalid_property_identifier}
            else
              :ok
            end),
         nil <- if(ack.property_array_index == 0, do: {:error, :invalid_array_index}),
         :ok <-
           if(ack.item_count == 0 and ack.first_sequence_number != nil,
             do: {:error, :invalid_first_sequence_number_value},
             else: :ok
           ),
         :ok <-
           if(
             ack.first_sequence_number == nil or
               ApplicationTags.valid_uint?(ack.first_sequence_number, 32),
             do: :ok,
             else: {:error, :invalid_first_sequence_number_value}
           ),
         {:ok, obj, _header} <-
           ApplicationTags.encode_value({:object_identifier, ack.object_identifier}),
         property_id = Constants.by_name_atom(:property_identifier, ack.property_identifier),
         {:ok, property, _header} <-
           ApplicationTags.encode_value({:enumerated, property_id}),
         {:ok, array_index} <-
           (if ack.property_array_index do
              with {:ok, index, _header} <-
                     ApplicationTags.encode_value({:unsigned_integer, ack.property_array_index}),
                   do: {:ok, {:tagged, {2, index, byte_size(index)}}}
            else
              {:ok, nil}
            end),
         {:ok, result_flags, _header} <- encode_result_flag(ack.result_flags),
         {:ok, item_count, _header} <-
           ApplicationTags.encode_value({:unsigned_integer, ack.item_count}),
         {:ok, value} <- encode_item_data(ack.item_data),
         :ok <- validate_item_count(ack.item_count, value, ack.object_identifier, property_id),
         {:ok, first_seq_num} <-
           (if ack.first_sequence_number do
              with {:ok, num, _header} <-
                     ApplicationTags.encode_value({:unsigned_integer, ack.first_sequence_number}),
                   do: {:ok, {:tagged, {6, num, byte_size(num)}}}
            else
              {:ok, nil}
            end) do
      parameters = [
        {:tagged, {0, obj, byte_size(obj)}},
        {:tagged, {1, property, byte_size(property)}},
        array_index,
        {:tagged, {3, result_flags, byte_size(result_flags)}},
        {:tagged, {4, item_count, byte_size(item_count)}},
        {:constructed, {5, value, 0}},
        first_seq_num
      ]

      new_ack = %ComplexACK{
        invoke_id: invoke_id,
        sequence_number: nil,
        proposed_window_size: nil,
        service: @service_name,
        payload: Enum.reject(parameters, &is_nil/1)
      }

      {:ok, new_ack}
    end
  end

  def to_apdu(%__MODULE__{} = _ack, _invoke_id) do
    {:error, :invalid_parameter}
  end

  @spec validate_item_count(
          non_neg_integer(),
          ApplicationTags.encoding_list(),
          ObjectIdentifier.t(),
          non_neg_integer()
        ) :: :ok | {:error, :invalid_item_count}
  defp validate_item_count(count, tags, object_identifier, property)

  defp validate_item_count(0, [], _object_identifier, _property), do: :ok

  # Each standard log record starts with its timestamp in context tag 0.
  defp validate_item_count(
         count,
         [{:constructed, {0, [date: _date, time: _time], _length}} | _rest] = tags,
         %ObjectIdentifier{type: type},
         @log_buffer
       )
       when type in [:trend_log, :trend_log_multiple, :event_log] do
    timestamps =
      Enum.count_until(
        tags,
        &match?({:constructed, {0, [date: _date, time: _time], _length}}, &1),
        count + 1
      )

    if count == timestamps, do: :ok, else: {:error, :invalid_item_count}
  end

  # The fallback treats each top-level tag as one item.
  defp validate_item_count(count, tags, _object_identifier, _property)
       when is_integer(count) and count > 0 do
    if Enum.count_until(tags, fn _tag -> true end, count + 1) == count,
      do: :ok,
      else: {:error, :invalid_item_count}
  end

  defp validate_item_count(_count, _tags, _object_identifier, _property),
    do: {:error, :invalid_item_count}

  defp encode_result_flag(%ResultFlags{} = flags) do
    ApplicationTags.encode_value(
      {:bitstring, {flags.first_item, flags.last_item, flags.more_items}}
    )
  end

  defp encode_item_data(list) when is_list(list) do
    result =
      Enum.reduce_while(list, {:ok, []}, fn item, {:ok, acc} ->
        case ApplicationTags.Encoding.to_encoding(item) do
          {:ok, val} -> {:cont, {:ok, [val | acc]}}
          term -> {:halt, term}
        end
      end)

    case result do
      {:ok, list} ->
        {:ok, Enum.reverse(list)}

      term ->
        term
    end
  end
end
