defmodule BACnet.Protocol.Services.LifeSafetyOperation do
  @moduledoc """
  This module represents the BACnet Life Safety Operation service.

  The Life Safety Operation service is used to provide a mechanism for human operators to silence audible or visual appliances,
  reset notification appliances, or unsilence previously silenced appliances.

  ### Service Description (ASHRAE 135)

  > The LifeSafetyOperation service is intended for use in fire, life safety and security systems to provide a mechanism for
  > conveying specific instructions from a human operator to accomplish any of the following objectives:
  >   (a) silence audible or visual notification appliances,
  >   (b) reset latched notification appliances, or
  >   (c) unsilence previously silenced audible or visual notification appliances.
  > Ensuring that the LifeSafetyOperation request actually comes from a person with appropriate authority is a local matter.

  ### Service Procedure (ASHRAE 135)

  > The responding BACnet-user shall first verify the validity of the 'Object Identifier' parameter and return a 'Result(-)' response
  > with the appropriate error class and code if the 'Request' is invalid or if the 'Object Identifier' parameter is present and
  > specifies an object that is either unknown or does not represent an appropriate request for this object type.
  > If the 'Object Identifier' parameter is not present, then the responding BACnet-user shall attempt to operate all applicable
  > objects in the device based on the 'Request' parameter. If the 'Object Identifier' parameter is present, the responding
  > BACnet-user shall attempt to silence or reset the object specified in the 'Object Identifier' parameter based on the 'Request'
  > parameter. In either case, the responding BACnet-user shall issue a Result(+) primitive.

  ### Result(-) Errors (ASHRAE 135)

  The 'Result(-)' parameter shall indicate that the service request has failed. The reason for the failure shall be specified by the
  'Error Type' parameter.

  The 'Error Class' and 'Error Code' are per Clause 18. The service procedure specifically validates the 'Request' and (if
  present) the 'Object Identifier' parameter - invalid values result in an appropriate error from Clause 18.
  """

  alias BACnet.Protocol
  alias BACnet.Protocol.ApplicationTags
  alias BACnet.Protocol.Constants

  import Protocol.Utility, only: [pattern_extract_tags: 4]
  require Constants

  @behaviour Protocol.Services.Behaviour

  @typedoc """
  Parameters for the Life Safety Operation service.
  """
  @type t :: %__MODULE__{
          requesting_process_identifier: ApplicationTags.unsigned32(),
          requesting_source: String.t(),
          request: Constants.life_safety_operation() | non_neg_integer(),
          object_identifier: Protocol.ObjectIdentifier.t() | nil
        }

  @fields [
    :requesting_process_identifier,
    :requesting_source,
    :request,
    :object_identifier
  ]
  @enforce_keys @fields
  defstruct @fields

  @service_name Constants.macro_assert_name(
                  :confirmed_service_choice,
                  :life_safety_operation
                )

  @doc """
  Get the service name atom.
  """
  @spec get_name() :: atom()
  def get_name(), do: @service_name

  @doc """
  Whether the service is of type confirmed or unconfirmed.
  """
  @spec confirmed?() :: true
  def confirmed?(), do: true

  @doc """
  Converts the given Confirmed Service Request into a Life Safety Operation Service.
  """
  @spec from_apdu(Protocol.APDU.ConfirmedServiceRequest.t()) ::
          {:ok, t()} | {:error, term()}
  def from_apdu(
        %Protocol.APDU.ConfirmedServiceRequest{
          service: @service_name
        } = request
      ) do
    with {:ok, process_identifier, rest} <-
           pattern_extract_tags(
             request.parameters,
             {:tagged, {0, _t, _l}},
             :unsigned_integer,
             false
           ),
         :ok <-
           if(ApplicationTags.valid_uint?(process_identifier, 32),
             do: :ok,
             else: {:error, :invalid_process_identifier_value}
           ),
         {:ok, source, rest} <-
           pattern_extract_tags(rest, {:tagged, {1, _t, _l}}, :character_string, false),
         {:ok, request, rest} <-
           pattern_extract_tags(rest, {:tagged, {2, _t, _l}}, :enumerated, false),
         :ok <-
           if(ApplicationTags.valid_uint?(request, 16),
             do: :ok,
             else: {:error, {:unknown_life_safety_operation, request}}
           ),
         {:ok, object_identifier, _rest} <-
           pattern_extract_tags(rest, {:tagged, {3, _t, _l}}, :object_identifier, true) do
      operation = %__MODULE__{
        requesting_process_identifier: process_identifier,
        requesting_source: source,
        request: Constants.by_value(:life_safety_operation, request, request),
        object_identifier: object_identifier
      }

      {:ok, operation}
    else
      {:error, :missing_pattern} -> {:error, :invalid_request_parameters}
      {:error, _err} = err -> err
    end
  end

  def from_apdu(%Protocol.APDU.ConfirmedServiceRequest{} = _request) do
    {:error, :invalid_request}
  end

  @doc """
  Get the Confirmed Service request for the given Life Safety Operation Service.

  See the `BACnet.Protocol.Services.Protocol` function documentation for more information.
  """
  @spec to_apdu(t(), Keyword.t()) ::
          {:ok, Protocol.APDU.ConfirmedServiceRequest.t()}
          | {:error, term()}
  def to_apdu(%__MODULE__{} = service, request_data) do
    with :ok <-
           if(ApplicationTags.valid_uint?(service.requesting_process_identifier, 32),
             do: :ok,
             else: {:error, :invalid_process_identifier_value}
           ),
         {:ok, process_id, _header} <-
           ApplicationTags.encode_value(
             {:unsigned_integer, service.requesting_process_identifier}
           ),
         {:ok, source, _header} <-
           ApplicationTags.encode_value({:character_string, service.requesting_source}),
         request_code =
           Constants.by_name(:life_safety_operation, service.request, service.request),
         :ok <-
           if(is_integer(request_code) and ApplicationTags.valid_uint?(request_code, 16),
             do: :ok,
             else: {:error, {:unknown_life_safety_operation, service.request}}
           ),
         {:ok, request, _header} <-
           ApplicationTags.encode_value({:enumerated, request_code}),
         {:ok, object_identifier} <-
           (case service.object_identifier do
              nil ->
                {:ok, []}

              _term ->
                with {:ok, bytes, _header} <-
                       ApplicationTags.encode_value(
                         {:object_identifier, service.object_identifier}
                       ) do
                  {:ok, [{:tagged, {3, bytes, byte_size(bytes)}}]}
                end
            end) do
      req = %Protocol.APDU.ConfirmedServiceRequest{
        segmented_response_accepted:
          Keyword.get(request_data, :segmented_response_accepted, true),
        max_segments: request_data[:max_segments] || :more_than_64,
        max_apdu:
          request_data[:max_apdu] ||
            Constants.macro_by_name(:max_apdu_length_accepted_value, :octets_1476),
        invoke_id: request_data[:invoke_id] || 0,
        sequence_number: nil,
        proposed_window_size: nil,
        service: @service_name,
        parameters: [
          {:tagged, {0, process_id, byte_size(process_id)}},
          {:tagged, {1, source, byte_size(source)}},
          {:tagged, {2, request, byte_size(request)}}
          | object_identifier
        ]
      }

      {:ok, req}
    end
  end

  defimpl Protocol.Services.Protocol do
    alias BACnet.Protocol
    alias BACnet.Protocol.Constants
    require Constants

    @spec get_name(@for.t()) :: atom()
    def get_name(%@for{} = _service), do: @for.get_name()

    @spec confirmed?(@for.t()) :: boolean()
    def confirmed?(%@for{} = _service), do: @for.confirmed?()

    @spec to_apdu(@for.t(), Keyword.t()) ::
            {:ok, Protocol.APDU.ConfirmedServiceRequest.t()}
            | {:error, term()}
    def to_apdu(%@for{} = service, request_data), do: @for.to_apdu(service, request_data)
  end
end
