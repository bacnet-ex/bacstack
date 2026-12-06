defmodule BACnet.Stack.ClientCoverageTest do
  alias BACnet.Protocol.APDU
  alias BACnet.Protocol.ApplicationTags.Encoding
  alias BACnet.Protocol.BvlcForwardedNPDU
  alias BACnet.Protocol.Constants
  alias BACnet.Protocol.NPCI
  alias BACnet.Protocol.NpciTarget
  alias BACnet.Protocol.ObjectIdentifier
  alias BACnet.Protocol.Services.WriteProperty
  alias BACnet.Stack.Client
  alias BACnet.Stack.EncoderProtocol
  alias BACnet.Stack.SegmentationEndpoint
  alias BACnet.Stack.Segmentator
  alias BACnet.Stack.SegmentsStore
  alias BACnet.Test.Stack.ApduFactory
  alias BACnet.Test.Stack.FakeTransport
  alias BACnet.Test.Stack.FakeTransport.Limited

  require Constants

  use BACnet.Test.Stack.Case, async: true

  @moduletag :stack
  @moduletag :client

  @dest :peer

  defmodule DynamicNpduTransport do
    @moduledoc false
    @behaviour BACnet.Stack.TransportBehaviour

    defdelegate bacnet_protocol(), to: FakeTransport
    defdelegate max_apdu_length(), to: FakeTransport
    defdelegate max_npdu_length(), to: FakeTransport
    defdelegate max_ext_npdu_length(), to: FakeTransport
    defdelegate open(callback, opts), to: FakeTransport
    defdelegate close(transport), to: FakeTransport
    defdelegate get_broadcast_address(transport), to: FakeTransport
    defdelegate get_local_address(transport), to: FakeTransport
    defdelegate destination_routed?(transport, destination), to: FakeTransport
    defdelegate valid_destination?(destination), to: FakeTransport
    defdelegate send(portal, destination, data, opts), to: FakeTransport

    def get_portal(transport), do: GenServer.whereis(transport)

    def max_npdu_length({:global, _name}, opts) do
      if opts[:allow_extended_apdu], do: max_ext_npdu_length(), else: max_npdu_length()
    end
  end

  setup do
    {:ok, transport} = FakeTransport.start_link()
    {:ok, segmentator} = Segmentator.start_link(apdu_timeout: 60_000, apdu_retries: 0)
    {:ok, store} = SegmentsStore.start_link(apdu_timeout: 60_000, apdu_retries: 1)

    opts = [
      transport: {FakeTransport, transport},
      segmentator: segmentator,
      segments_store: store,
      notification_receiver: self(),
      apdu_timeout: 60_000,
      apdu_retries: 1
    ]

    {:ok, client} = Client.start_link(opts)

    %{
      client: client,
      transport: transport,
      segmentator: segmentator,
      store: store,
      opts: opts
    }
  end

  test "transport module atom is used as the registered process", %{
    segmentator: segmentator,
    store: store
  } do
    name = FakeTransport
    {:ok, _pid} = FakeTransport.start_link(name: name)

    assert {:ok, client} =
             Client.start_link(
               transport: name,
               segmentator: segmentator,
               segments_store: store,
               apdu_timeout: 60_000
             )

    assert {^name, ^name, ^name} = Client.get_transport(client)
  end

  test "start_link accepts every documented server shape and rejects the rest", %{
    transport: transport,
    segmentator: segmentator,
    store: store
  } do
    base = [transport: {FakeTransport, transport}, apdu_timeout: 60_000]

    assert {:ok, _client} =
             Client.start_link(
               base ++
                 [
                   segmentator: segmentator,
                   segments_store: store,
                   notification_receiver: :client_coverage_receiver,
                   npci_source: %NpciTarget{net: 1, address: nil}
                 ]
             )

    registry = :client_coverage_store_registry
    store_name = {:via, Registry, {registry, :segments_store}}
    segmentator_name = :client_coverage_segmentator

    start_supervised!({Registry, keys: :unique, name: registry})
    start_supervised!({SegmentsStore, name: store_name})
    start_supervised!({Segmentator, name: segmentator_name})

    assert {:ok, _client} =
             Client.start_link(
               base ++
                 [
                   segmentator: {segmentator_name, node()},
                   segments_store: store_name
                 ]
             )

    port = Port.open({:spawn, "cat"}, [:binary])

    assert {:ok, _client} =
             Client.start_link(
               base ++
                 [
                   segmentator: segmentator,
                   segments_store: store,
                   notification_receiver: port
                 ]
             )

    Port.close(port)

    assert {:ok, _client} =
             Client.start_link(
               base ++
                 [
                   segmentator: segmentator,
                   segments_store: store,
                   notification_receiver: [self(), :client_coverage_dead_name]
                 ]
             )

    raw = IO.iodata_to_binary(EncoderProtocol.encode(ApduFactory.who_is()))

    {:ok, with_dead} =
      Client.start_link(
        base ++
          [
            segmentator: segmentator,
            segments_store: store,
            notification_receiver: [self(), :client_coverage_dead_name]
          ]
      )

    send(
      with_dead,
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, :original_unicast, NPCI.new([]), raw}, transport}
    )

    sync(with_dead)
    assert_received {:bacnet_client, nil, %APDU.UnconfirmedServiceRequest{}, _, ^with_dead}

    assert_raise ArgumentError, ~r/apdu_retries/, fn ->
      Client.start_link(
        base ++ [segmentator: segmentator, segments_store: store, apdu_retries: -1]
      )
    end

    assert_raise ArgumentError, ~r/apdu_timeout/, fn ->
      Client.start_link(
        transport: {FakeTransport, transport},
        segmentator: segmentator,
        segments_store: store,
        apdu_timeout: 0
      )
    end

    assert_raise ArgumentError, ~r/disable_app_timeout/, fn ->
      Client.start_link(
        base ++ [segmentator: segmentator, segments_store: store, disable_app_timeout: :yes]
      )
    end

    assert_raise ArgumentError, ~r/disable_invoke_id_management/, fn ->
      Client.start_link(
        base ++
          [segmentator: segmentator, segments_store: store, disable_invoke_id_management: :yes]
      )
    end

    assert_raise ArgumentError, ~r/notification_receiver/, fn ->
      Client.start_link(
        base ++ [segmentator: segmentator, segments_store: store, notification_receiver: "no"]
      )
    end

    assert_raise ArgumentError, ~r/notification_receiver/, fn ->
      Client.start_link(
        base ++ [segmentator: segmentator, segments_store: store, notification_receiver: ["no"]]
      )
    end

    assert_raise ArgumentError, ~r/npci_source/, fn ->
      Client.start_link(
        base ++ [segmentator: segmentator, segments_store: store, npci_source: :no]
      )
    end

    assert_raise ArgumentError, ~r/segmentator/, fn ->
      Client.start_link(base ++ [segmentator: "no", segments_store: store])
    end

    assert_raise ArgumentError, ~r/segments_store/, fn ->
      Client.start_link(base ++ [segmentator: segmentator, segments_store: "no"])
    end

    assert_raise ArgumentError, ~r/segmented_rcv_window_overwrite/, fn ->
      Client.start_link(
        base ++
          [segmentator: segmentator, segments_store: store, segmented_rcv_window_overwrite: :no]
      )
    end

    assert_raise ArgumentError, ~r/transport/, fn ->
      Client.start_link(segmentator: segmentator, segments_store: store, transport: "no")
    end

    assert_raise ArgumentError, ~r/not loaded/, fn ->
      Client.start_link(
        segmentator: segmentator,
        segments_store: store,
        transport: {NotALoadedTransport, self()}
      )
    end

    port = Port.open({:spawn, "cat"}, [:binary])
    parent = self()

    # init calls the transport with the port. That raises inside the new
    # process, and the link would kill this process before it can report
    # the start result
    spawn(fn ->
      Process.flag(:trap_exit, true)

      send(
        parent,
        {:port_transport,
         Client.start_link(
           segmentator: self(),
           segments_store: self(),
           transport: {FakeTransport, port}
         )}
      )
    end)

    assert_receive {:port_transport, {:error, {:function_clause, stack}}}, 1_000
    assert {GenServer, :whereis, _arity, _location} = hd(stack)
    Port.close(port)
  end

  test "start_link accepts tuple server names", %{
    transport: _transport,
    segmentator: segmentator,
    store: store
  } do
    reg = :"client_coverage_reg_#{System.unique_integer([:positive])}"
    {:ok, _registry} = Registry.start_link(keys: :unique, name: reg)
    via = {:via, Registry, {reg, :transport}}
    {:ok, _transport} = FakeTransport.start_link(name: via)

    assert {:ok, via_client} =
             Client.start_link(
               transport: {FakeTransport, via},
               segmentator: segmentator,
               segments_store: store,
               apdu_timeout: 60_000
             )

    assert {FakeTransport, ^via, ^via} = Client.get_transport(via_client)

    name = :"client_coverage_named_#{System.unique_integer([:positive])}"
    {:ok, _transport} = FakeTransport.start_link(name: name)

    assert {:ok, named} =
             Client.start_link(
               transport: {FakeTransport, name},
               segmentator: {:via, Registry, {reg, :segmentator}},
               segments_store: {__MODULE__, node()},
               notification_receiver: {__MODULE__, node()},
               apdu_timeout: 60_000
             )

    assert {FakeTransport, ^name, ^name} = Client.get_transport(named)

    local = {name, node()}

    assert {:ok, local_client} =
             Client.start_link(
               transport: {FakeTransport, local},
               segmentator: segmentator,
               segments_store: store,
               apdu_timeout: 60_000
             )

    assert {FakeTransport, ^local, ^local} = Client.get_transport(local_client)
  end

  test "send option validation", %{client: client} do
    assert_raise ArgumentError, ~r/max_apdu_length/, fn ->
      Client.send(client, @dest, ApduFactory.who_is(), max_apdu_length: 0)
    end

    assert_raise ArgumentError, ~r/max_segments/, fn ->
      Client.send(client, @dest, ApduFactory.who_is(), max_segments: 0)
    end

    assert_raise ArgumentError, ~r/segmentation_supported/, fn ->
      Client.send(client, @dest, ApduFactory.who_is(), segmentation_supported: :nope)
    end

    assert_raise ArgumentError, ~r/reply\/4/, fn ->
      Client.reply(client, make_ref(), ApduFactory.simple_ack(1), [:not_a_keyword])
    end
  end

  test "transport_call passes ok and error tuples through", %{client: client} do
    assert {:ok, :from_transport} =
             GenServer.call(client, {:transport_call, :scripted, [{:ok, :from_transport}]})

    assert {:error, :from_transport} =
             GenServer.call(client, {:transport_call, :scripted, [{:error, :from_transport}]})
  end

  test "get_broadcast_address returns the transport exception", %{
    client: client,
    transport: transport
  } do
    Process.unlink(transport)
    assert :ok = FakeTransport.set_crash_broadcast(transport, true)

    assert {:error, wrapped} = GenServer.call(client, :get_broadcast_address)
    assert inspect(wrapped) =~ "broadcast unavailable"
  end

  test "to_service raising is an invalid apdu and nothing is sent", %{client: client} do
    bad = %APDU.UnconfirmedServiceRequest{
      service: :who_is,
      parameters: [{:tagged, {0, <<1>>, 2}}, {:tagged, {1, <<1>>, 2}}]
    }

    assert {:error, {:invalid_apdu, {:rescue, %MatchError{}, _stack}, ^bad}} =
             Client.send(client, @dest, bad)

    refute_received {:fake_transport_send, _, _, _}
  end

  test "encode failure is returned from the server", %{opts: opts} do
    {:ok, client} = Client.start_link(Keyword.put(opts, :disable_invoke_id_management, true))
    ack = %{ApduFactory.complex_ack(1) | invoke_id: 300}

    assert {:error, {%ArgumentError{}, _stack}} = Client.send(client, @dest, ack)
    refute_received {:fake_transport_send, _, _, _}
  end

  test "a response that cannot be segmented sends abort apdu_too_long", %{client: client} do
    error = %APDU.Error{
      invoke_id: 3,
      service: :read_property,
      class: :device,
      code: :operational_problem,
      payload: [{:octet_string, :binary.copy(<<1>>, 80)}]
    }

    assert {:error, :apdu_too_long} =
             Client.send(client, @dest, error, max_apdu_length: 50)

    assert_received {:fake_transport_send, @dest, %APDU.Abort{reason: :apdu_too_long}, _opts}
  end

  test "a segmentable request the remote cannot accept returns segmentation_not_supported", %{
    client: client
  } do
    assert {:error, :segmentation_not_supported} =
             Client.send(client, @dest, long_confirmed_request(), max_apdu_length: 50)

    refute_received {:fake_transport_send, _, _, _}
  end

  test "a segmentable confirmed request is tracked without an apdu timer", %{
    client: client,
    transport: transport
  } do
    request = %{long_confirmed_request() | sequence_number: 0, proposed_window_size: 4}

    task =
      Task.async(fn ->
        Client.send(client, @dest, request,
          max_apdu_length: 80,
          max_segments: 16,
          segmentation_supported: Constants.macro_assert_name(:segmentation, :segmented_both)
        )
      end)

    assert_receive {:fake_transport_send, @dest, segment, _opts}

    assert {:incomplete, %BACnet.Protocol.IncompleteAPDU{sequence_number: 0}} =
             APDU.decode(segment)

    sync(client)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(task)
  end

  test "segmentator down fails an outgoing segmented request and releases the invoke ID", %{
    transport: transport,
    opts: opts
  } do
    segmentator =
      start_supervised!({Segmentator, apdu_timeout: 60_000, apdu_retries: 0}, restart: :temporary)

    client = start_supervised!({Client, Keyword.put(opts, :segmentator, segmentator)})
    request = %{long_confirmed_request() | sequence_number: 0, proposed_window_size: 4}

    task =
      Task.async(fn ->
        Client.send(client, @dest, request,
          max_apdu_length: 80,
          max_segments: 16,
          segmentation_supported: :segmented_both
        )
      end)

    assert_receive {:fake_transport_send, @dest, segment, _opts}

    assert {:incomplete, %{invoke_id: 0, sequence_number: 0, more_follows: true}} =
             APDU.decode(segment)

    assert %{segmented_role: :outgoing, timer: nil} =
             :sys.get_state(client).apdu_timers[{@dest, nil, 0}]

    Process.exit(segmentator, :kill)

    assert {:ok, {:error, {:segmentator_down, :killed}}} = Task.yield(task, 1_000)
    assert :sys.get_state(client).apdu_timers == %{}
    refute_received {:fake_transport_send, @dest, _, _opts}

    next_task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, next_request, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(next_request)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(next_task)
  end

  test "a request that cannot be segmented returns apdu_too_long and sends nothing", %{
    client: client
  } do
    who_is = %{
      ApduFactory.who_is()
      | parameters: [{:octet_string, :binary.copy(<<1>>, 80)}]
    }

    assert {:error, :apdu_too_long} =
             Client.send(client, @dest, who_is, max_apdu_length: 50)

    refute_received {:fake_transport_send, _, _, _}
  end

  test "a response the remote cannot accept segmented sends abort segmentation_not_supported", %{
    client: client
  } do
    ack = large_ack()

    assert {:error, :segmentation_not_supported} =
             Client.send(client, @dest, ack, max_apdu_length: 50)

    assert_received {:fake_transport_send, @dest,
                     %APDU.Abort{reason: :segmentation_not_supported}, _opts}
  end

  test "a segmentable response is handed to the segmentator", %{client: client} do
    assert :ok =
             Client.send(client, @dest, large_ack(),
               max_apdu_length: 80,
               max_segments: 16,
               segmentation_supported: Constants.macro_assert_name(:segmentation, :segmented_both)
             )

    assert_received {:fake_transport_send, @dest, segment, _opts}

    assert {:incomplete, %BACnet.Protocol.IncompleteAPDU{sequence_number: 0}} =
             APDU.decode(segment)
  end

  test "segmented receive is rejected when the remote segment count is too small", %{
    client: client
  } do
    assert {:error, :too_many_segments} =
             Client.send(client, @dest, large_ack(),
               max_apdu_length: 80,
               max_segments: 1,
               segmentation_supported:
                 Constants.macro_assert_name(:segmentation, :segmented_receive)
             )

    assert_received {:fake_transport_send, @dest, abort, _opts}
    assert %APDU.Abort{reason: :buffer_overflow} = abort
  end

  test "uses the per-send NPDU limit before the static extended limit", %{opts: opts} do
    transport_name = {:global, make_ref()}
    {:ok, transport} = FakeTransport.start_link(name: transport_name)

    {:ok, client} =
      Client.start_link(Keyword.put(opts, :transport, {DynamicNpduTransport, transport_name}))

    assert {DynamicNpduTransport, ^transport_name, ^transport} = Client.get_transport(client)

    request = large_unconfirmed_request()

    assert {:error, :apdu_too_long} = Client.send(client, @dest, request)
    refute_received {:fake_transport_send, _, _, _}

    assert :ok = Client.send(client, @dest, request, allow_extended_apdu: true)
    assert_received {:fake_transport_send, @dest, data, send_opts}
    assert data == EncoderProtocol.encode(request)
    assert send_opts[:allow_extended_apdu]
  end

  test "falls back to the static extended or standard NPDU limit", %{
    client: extended_client,
    opts: opts,
    transport: transport
  } do
    {:ok, limited_client} = Client.start_link(Keyword.put(opts, :transport, {Limited, transport}))
    request = large_unconfirmed_request()

    assert {:error, :apdu_too_long} = Client.send(limited_client, @dest, request)
    refute_received {:fake_transport_send, _, _, _}

    assert :ok = Client.send(extended_client, @dest, request)
    assert_received {:fake_transport_send, @dest, data, _opts}
    assert data == EncoderProtocol.encode(request)

    assert :ok = Client.send(limited_client, @dest, ApduFactory.who_is())
    assert_received {:fake_transport_send, @dest, _data, _opts}
  end

  test "timer address comes from destination and from npci", %{
    client: client,
    transport: transport
  } do
    req = ApduFactory.read_property()
    target = %NpciTarget{net: 4, address: <<9>>}

    task =
      Task.async(fn ->
        Client.send(client, @dest, req, destination: target, npci_id: target)
      end)

    assert_receive {:fake_transport_send, @dest, data, opts}
    assert opts[:destination] == target
    {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(data)
    sync(client)

    deliver(client, @dest, ApduFactory.simple_ack(0), transport, NPCI.new(source: target))
    assert {:ok, %APDU.SimpleACK{}} = Task.await(task)

    npci = NPCI.new(destination: %NpciTarget{net: 4, address: <<9>>})

    task =
      Task.async(fn ->
        Client.send(client, @dest, req,
          npci: npci,
          destination: %NpciTarget{net: 99, address: <<9>>}
        )
      end)

    assert_receive {:fake_transport_send, @dest, data, _opts}
    {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(data)
    sync(client)

    deliver(
      client,
      @dest,
      ApduFactory.simple_ack(0),
      transport,
      NPCI.new(source: %NpciTarget{net: 4, address: <<9>>})
    )

    assert {:ok, %APDU.SimpleACK{}} = Task.await(task)

    npci = NPCI.new(destination: %NpciTarget{net: 4, address: nil})

    task =
      Task.async(fn ->
        Client.send(client, @dest, req, npci: npci)
      end)

    assert_receive {:fake_transport_send, @dest, data, _opts}
    {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(data)
    sync(client)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{}} = Task.await(task)
  end

  test "a response npci source falls back to the nil npci target timer", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _data, _opts}
    sync(client)

    deliver(
      client,
      @dest,
      ApduFactory.simple_ack(0),
      transport,
      NPCI.new(source: %NpciTarget{net: 1, address: <<9>>})
    )

    assert {:ok, %APDU.SimpleACK{}} = Task.await(task)
  end

  test "returning one invoke id while others are in flight keeps the queue", %{
    client: client,
    transport: transport
  } do
    first = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _, _}
    second = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _, _}
    sync(client)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(first)
    deliver(client, @dest, ApduFactory.simple_ack(1), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 1}} = Task.await(second)
  end

  test "the 257th confirmed send waits for a free invoke id", %{client: client} do
    tasks =
      for _request_index <- 1..256 do
        task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
        assert_receive {:fake_transport_send, @dest, _data, _opts}, 1_000
        task
      end

    overflow = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    sync(client)
    refute_receive {:fake_transport_send, @dest, _, _}, 50
    assert Process.alive?(overflow.pid)

    Enum.each(tasks, &Task.shutdown(&1, :brutal_kill))
    Task.shutdown(overflow, :brutal_kill)
  end

  test "timed out requests release invoke ids beyond the allocation capacity", %{
    client: client,
    transport: transport
  } do
    assert :ok = Client.configure(client, apdu_retries: 0)

    for _request_index <- 1..257 do
      task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
      assert_receive {:fake_transport_send, @dest, data, _opts}, 1_000
      assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: invoke_id}} = APDU.decode(data)

      fire_apdu_timer(client, {@dest, nil, invoke_id})
      assert {:error, :apdu_timeout} = Task.await(task)
    end

    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, data, _opts}, 1_000
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: invoke_id}} = APDU.decode(data)
    deliver(client, @dest, ApduFactory.simple_ack(invoke_id), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: ^invoke_id}} = Task.await(task)
  end

  test "segmentator done rearms the apdu timer and the next tick times out", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _, _}
    sync(client)

    send(
      client,
      {:done,
       {:apdu_timer_setup, SegmentationEndpoint.new(FakeTransport, transport, @dest), :requester,
        {@dest, nil, 0}}}
    )

    sync(client)
    fire_apdu_timer(client, {@dest, nil, 0})
    assert {:error, :apdu_timeout} = Task.await(task)
  end

  test "segmentator cancel drops the timer without answering", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _, _}
    sync(client)

    send(
      client,
      {:cancelled,
       {:apdu_timer_setup, SegmentationEndpoint.new(FakeTransport, transport, @dest), :requester,
        {@dest, nil, 0}}}
    )

    sync(client)
    refute_receive {:fake_transport_send, _, _, _}, 20
    Task.shutdown(task, :brutal_kill)
    assert {FakeTransport, _transport, _portal} = Client.get_transport(client)
  end

  test "an unknown segmentator timer key is ignored", %{client: client, transport: transport} do
    send(
      client,
      {:done,
       {:apdu_timer_setup, SegmentationEndpoint.new(FakeTransport, transport, :missing),
        :requester, {:missing, nil, 4}}}
    )

    send(client, {:timeout, make_ref(), {:apdu_timer, {:missing, nil, 4}}})
    assert {FakeTransport, ^transport, ^transport} = Client.get_transport(client)
  end

  test "resend failure retries the request and completes on a later response", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, original, _}

    attempts = :counters.new(1, [])

    assert :ok =
             FakeTransport.set_send_result(transport, fn @dest, _data, _opts ->
               :counters.add(attempts, 1, 1)
               if :counters.get(attempts, 1) == 1, do: {:error, :down}, else: :ok
             end)

    fire_apdu_timer(client, {@dest, nil, 0})
    assert_receive {:fake_transport_send, @dest, ^original, _}
    assert_receive {:fake_transport_send, @dest, ^original, _}
    sync(client)
    assert :counters.get(attempts, 1) == 2
    assert Process.alive?(task.pid)

    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(task)
  end

  test "a consumed reply reference cannot answer a new request with the same invoke id", %{
    client: client,
    transport: transport
  } do
    old_ref = deliver_request(client, transport, 5)
    assert :ok = Client.reply(client, old_ref, ApduFactory.simple_ack(5))
    assert_received {:fake_transport_send, @dest, _, _}

    new_ref = deliver_request(client, transport, 5)
    assert new_ref != old_ref
    assert {:error, :app_timeout} = Client.reply(client, old_ref, ApduFactory.simple_ack(5))
    refute_received {:fake_transport_send, @dest, _, _}

    assert :ok = Client.reply(client, new_ref, ApduFactory.simple_ack(5))
    assert_received {:fake_transport_send, @dest, _, _}
  end

  test "reply to a forwarded npdu uses the originating address", %{
    client: client,
    transport: transport
  } do
    forwarded = %BvlcForwardedNPDU{originating_ip: {10, 1, 2, 3}, originating_port: 47_808}
    raw = IO.iodata_to_binary(EncoderProtocol.encode(ApduFactory.read_property(invoke_id: 6)))

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, forwarded, NPCI.new(expects_reply: true), raw}, transport}
    )

    sync(client)

    assert_received {:bacnet_client, ref, %APDU.ConfirmedServiceRequest{invoke_id: 6}, _, ^client}
    assert :ok = Client.reply(client, ref, ApduFactory.simple_ack(6))
    assert_received {:fake_transport_send, {{10, 1, 2, 3}, 47_808}, _reply, _opts}
  end

  test "reply send failure keeps the request so a later reply can succeed", %{
    client: client,
    transport: transport
  } do
    ref = deliver_request(client, transport, 5)
    assert :ok = FakeTransport.set_send_result(transport, {:error, :busy})
    assert {:error, :busy} = Client.reply(client, ref, ApduFactory.simple_ack(5))
    assert :ok = FakeTransport.set_send_result(transport, :ok)
    assert :ok = Client.reply(client, ref, ApduFactory.simple_ack(5))
    assert_received {:fake_transport_send, @dest, reply, _opts}
    assert {:ok, %APDU.SimpleACK{invoke_id: 5}} = APDU.decode(reply)
  end

  test "unspecified max segments on the request becomes 2 for the reply", %{
    client: client,
    transport: transport
  } do
    request = %{
      ApduFactory.read_property(invoke_id: 4)
      | max_segments: :unspecified,
        max_apdu: 128
    }

    raw = IO.iodata_to_binary(EncoderProtocol.encode(request))

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, :original_unicast, NPCI.new(expects_reply: true), raw}, transport}
    )

    sync(client)
    assert_received {:bacnet_client, ref, _, _, ^client}

    ack = %{large_ack() | payload: [{:octet_string, :binary.copy(<<7>>, 400)}]}
    assert {:error, :too_many_segments} = Client.reply(client, ref, ack)
    assert_received {:fake_transport_send, @dest, abort, _opts}
    assert %APDU.Abort{reason: :buffer_overflow} = abort
  end

  test "reply timer sends abort and a later reply is an app timeout", %{
    client: client,
    transport: transport
  } do
    _ref = deliver_request(client, transport, 7)
    send(client, {:reply_timer, {@dest, nil, 7}})
    assert_receive {:fake_transport_send, @dest, abort, _opts}
    assert {:ok, %APDU.Abort{reason: :application_exceeded_reply_time}} = APDU.decode(abort)
    assert {:error, :app_timeout} = Client.reply(client, make_ref(), ApduFactory.simple_ack(7))
  end

  test "reply timer send failure retries once", %{client: client, transport: transport} do
    ref = deliver_request(client, transport, 8)
    assert :ok = FakeTransport.set_send_result(transport, {:error, :down})
    send(client, {:reply_timer, {@dest, nil, 8}})
    sync(client)
    send(client, {:reply_timer, {@dest, nil, 8}})
    sync(client)
    assert :ok = FakeTransport.set_send_result(transport, :ok)
    assert {:error, :app_timeout} = Client.reply(client, ref, ApduFactory.simple_ack(8))
  end

  test "an unknown reply timer key is ignored", %{client: client, transport: transport} do
    send(client, {:reply_timer, {:missing, nil, 1}})
    assert {FakeTransport, ^transport, ^transport} = Client.get_transport(client)
  end

  test "duplicate confirmed requests are delivered once", %{client: client, transport: transport} do
    raw = IO.iodata_to_binary(EncoderProtocol.encode(ApduFactory.read_property(invoke_id: 3)))

    frame =
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, :original_unicast,
        NPCI.new(expects_reply: true, source: %NpciTarget{net: 2, address: <<15>>}), raw},
       transport}

    send(client, frame)
    send(client, frame)
    sync(client)

    assert_received {:bacnet_client, ref, %APDU.ConfirmedServiceRequest{invoke_id: 3}, _, ^client}
    refute_received {:bacnet_client, _, _, _, _}
    assert :ok = Client.reply(client, ref, ApduFactory.simple_ack(3))
  end

  test "per-source timeout is selected for the matching npci target", %{
    client: client,
    transport: transport
  } do
    assert :ok = Client.add_apdu_timeout(client, @dest, %NpciTarget{net: 2, address: <<15>>}, 1)
    raw = IO.iodata_to_binary(EncoderProtocol.encode(ApduFactory.read_property(invoke_id: 2)))

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, :original_unicast,
        NPCI.new(expects_reply: true, source: %NpciTarget{net: 2, address: <<15>>}), raw},
       transport}
    )

    sync(client)
    assert_received {:bacnet_client, _ref, %APDU.ConfirmedServiceRequest{}, _, ^client}
    assert_receive {:fake_transport_send, @dest, abort, _opts}, 1_000
    assert {:ok, %APDU.Abort{reason: :application_exceeded_reply_time}} = APDU.decode(abort)

    assert :ok = Client.add_apdu_timeout(client, :other, nil, 60_000)
    assert :ok = Client.add_apdu_timeout(client, @dest, nil, 1)

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, :original_unicast,
        NPCI.new(expects_reply: true, source: %NpciTarget{net: 2, address: <<21>>}), raw},
       transport}
    )

    sync(client)

    assert_received {:bacnet_client, _ref, %APDU.ConfirmedServiceRequest{invoke_id: 2}, _,
                     ^client}

    assert_receive {:fake_transport_send, @dest, fallback_abort, _opts}, 1_000

    assert {:ok, %APDU.Abort{reason: :application_exceeded_reply_time}} =
             APDU.decode(fallback_abort)
  end

  test "incoming requests distinguish networks while deduplicating the same complete target", %{
    client: client,
    transport: transport
  } do
    target_a = %NpciTarget{net: 10, address: <<7>>}
    target_b = %NpciTarget{net: 20, address: <<7>>}
    request = ApduFactory.read_property(invoke_id: 3)

    for target <- [target_a, target_b, target_a] do
      deliver(client, @dest, request, transport, NPCI.new(expects_reply: true, source: target))
    end

    sync(client)

    assert_received {:bacnet_client, ref_a, %APDU.ConfirmedServiceRequest{invoke_id: 3},
                     {@dest, _, %NPCI{source: ^target_a}}, ^client}

    assert_received {:bacnet_client, ref_b, %APDU.ConfirmedServiceRequest{invoke_id: 3},
                     {@dest, _, %NPCI{source: ^target_b}}, ^client}

    assert ref_a != ref_b
    refute_received {:bacnet_client, _, _, _, _}

    for {ref, target} <- [{ref_a, target_a}, {ref_b, target_b}] do
      assert :ok = Client.reply(client, ref, ApduFactory.simple_ack(3))
      assert_received {:fake_transport_send, @dest, reply, opts}
      assert {:ok, %APDU.SimpleACK{invoke_id: 3}} = APDU.decode(reply)
      assert opts[:destination] == target
    end
  end

  test "an exact network timeout overrides the generic fallback without affecting another network",
       %{
         client: client,
         transport: transport
       } do
    target_a = %NpciTarget{net: 10, address: <<7>>}
    target_b = %NpciTarget{net: 20, address: <<7>>}
    assert :ok = Client.add_apdu_timeout(client, @dest, nil, 60_000)
    assert :ok = Client.add_apdu_timeout(client, @dest, target_a, 1)
    request = ApduFactory.read_property(invoke_id: 3)

    deliver(client, @dest, request, transport, NPCI.new(expects_reply: true, source: target_a))
    sync(client)
    assert_received {:bacnet_client, _, %APDU.ConfirmedServiceRequest{}, _, ^client}
    assert_receive {:fake_transport_send, @dest, abort, opts}, 1_000
    assert {:ok, %APDU.Abort{reason: :application_exceeded_reply_time}} = APDU.decode(abort)
    assert opts[:destination] == target_a

    deliver(client, @dest, request, transport, NPCI.new(expects_reply: true, source: target_b))
    sync(client)
    assert_received {:bacnet_client, ref, %APDU.ConfirmedServiceRequest{}, _, ^client}
    assert :ok = Client.reply(client, ref, ApduFactory.simple_ack(3))
    assert_received {:fake_transport_send, @dest, reply, opts}
    assert {:ok, %APDU.SimpleACK{}} = APDU.decode(reply)
    assert opts[:destination] == target_b
  end

  test "a routed request timeout releases its target's invoke id", %{
    client: client,
    transport: transport
  } do
    target = %NpciTarget{net: 10, address: <<7>>}
    assert :ok = Client.configure(client, apdu_retries: 0)

    task =
      Task.async(fn ->
        Client.send(client, @dest, ApduFactory.read_property(),
          destination: target,
          npci_id: target
        )
      end)

    assert_receive {:fake_transport_send, @dest, data, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(data)
    fire_apdu_timer(client, {@dest, target, 0})
    assert {:error, :apdu_timeout} = Task.await(task)

    task =
      Task.async(fn ->
        Client.send(client, @dest, ApduFactory.read_property(),
          destination: target,
          npci_id: target
        )
      end)

    assert_receive {:fake_transport_send, @dest, data, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(data)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport, NPCI.new(source: target))
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(task)
  end

  test "abort, error, and reject with no in-flight request are delivered", %{
    client: client,
    transport: transport
  } do
    deliver(client, @dest, ApduFactory.abort(1), transport)
    deliver(client, @dest, ApduFactory.reject(1), transport)

    deliver(
      client,
      @dest,
      %APDU.Error{
        invoke_id: 1,
        service: :read_property,
        class: :device,
        code: :operational_problem,
        payload: []
      },
      transport
    )

    sync(client)
    assert_received {:bacnet_client, nil, %APDU.Abort{}, _, ^client}
    assert_received {:bacnet_client, nil, %APDU.Reject{}, _, ^client}
    assert_received {:bacnet_client, nil, %APDU.Error{}, _, ^client}

    deliver(
      client,
      @dest,
      ApduFactory.simple_ack(4),
      transport,
      NPCI.new(source: %NpciTarget{net: 2, address: <<15>>})
    )

    sync(client)
    assert_received {:bacnet_client, nil, %APDU.SimpleACK{invoke_id: 4}, _, ^client}
  end

  test "segment ack for an unknown sequence is ignored", %{client: client, transport: transport} do
    deliver(client, @dest, ApduFactory.segment_ack(4), transport)
    refute_receive {:bacnet_client, _, _, _, _}, 30
    assert {FakeTransport, ^transport, ^transport} = Client.get_transport(client)
  end

  test "a segmented confirmed request is joined and delivered with its original header", %{
    client: client,
    transport: transport
  } do
    segments = segmented_request()
    assert length(segments) > 1

    for segment <- segments do
      send(client, incoming(transport, segment))
      sync(client)
    end

    assert_receive {:fake_transport_send, @dest,
                    %APDU.SegmentACK{invoke_id: 9, sequence_number: 0}, _opts}

    assert_receive {:fake_transport_send, @dest,
                    %APDU.SegmentACK{invoke_id: 9, sequence_number: last}, _opts}

    assert last == length(segments) - 1

    assert_receive {:bacnet_client, ref,
                    %APDU.ConfirmedServiceRequest{
                      invoke_id: 9,
                      service: :read_property,
                      max_apdu: 1476,
                      max_segments: :more_than_64
                    }, _, ^client}

    assert is_reference(ref)
    assert {FakeTransport, ^transport, ^transport} = Client.get_transport(client)
  end

  test "a segmented complex ack is reassembled and completes the request", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, request, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(request)
    sync(client)

    for segment <- segmented_complex_ack(0) do
      send(client, incoming(transport, segment))
      sync(client)
    end

    assert {:ok,
            %APDU.ComplexACK{
              invoke_id: 0,
              service: :read_property,
              payload: [
                unsigned_integer: 1,
                unsigned_integer: 2,
                unsigned_integer: 3,
                octet_string: "\t\t\t\t\t\t\t\t\t\t\t\t"
              ]
            }} = Task.await(task)

    target = %NpciTarget{net: 2, address: <<15>>}

    task =
      Task.async(fn ->
        Client.send(client, @dest, ApduFactory.read_property(), destination: target)
      end)

    assert_receive {:fake_transport_send, @dest, request, _opts} when is_binary(request)
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(request)
    sync(client)

    for segment <- segmented_complex_ack(0) do
      send(client, incoming(transport, segment, NPCI.new(source: target)))
      sync(client)
    end

    assert {:ok, %APDU.ComplexACK{invoke_id: 0, service: :read_property}} = Task.await(task)
  end

  test "a segmented response timeout releases the invoke ID without resending the request", %{
    client: client,
    transport: transport,
    store: store
  } do
    target = %NpciTarget{net: 2, address: <<15>>}
    npci = NPCI.new(source: target)
    endpoint = SegmentationEndpoint.new(FakeTransport, transport, @dest, destination: target)
    request_key = {@dest, nil, 0}
    sequence_key = {endpoint, :requester, 0}
    [first | rest] = segmented_complex_ack(0)

    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, raw, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(raw)
    request_timer = :sys.get_state(client).apdu_timers[request_key].timer

    # A fragment that cannot start a sequence leaves the request timer running.
    send(client, incoming(transport, hd(rest), npci))
    sync(client)
    assert_received {:fake_transport_send, @dest, %APDU.Abort{}, _opts}
    assert :sys.get_state(client).apdu_timers[request_key].timer == request_timer

    send(client, incoming(transport, first, npci))
    sync(client)
    assert_received {:fake_transport_send, @dest, %APDU.SegmentACK{}, [destination: ^target]}
    assert Process.read_timer(request_timer) == false

    assert %{timer: nil, response_endpoint: ^endpoint} =
             :sys.get_state(client).apdu_timers[request_key]

    # Simulate a request timer message which was already in the mailbox.
    send(client, {:timeout, request_timer, {:apdu_timer, request_key}})
    sync(client)
    refute_received {:fake_transport_send, _, _, _}

    sequence = :sys.get_state(store).sequences[sequence_key]
    callback = {:timeout, sequence.callback_msg}
    Process.cancel_timer(sequence.timer)
    send(store, {:timeout, sequence.timer, sequence_key})
    assert {:error, :apdu_timeout} = Task.await(task)
    assert :sys.get_state(store).sequences == %{}
    refute_received {:fake_transport_send, _, _, _}

    next_task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, raw, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(raw)
    send(client, incoming(transport, first, npci))
    sync(client)
    send(client, callback)

    for segment <- rest do
      send(client, incoming(transport, segment, npci))
    end

    assert {:ok, %APDU.ComplexACK{invoke_id: 0}} = Task.await(next_task)
  end

  test "a simple ack during reassembly aborts the segmented response and releases the invoke ID",
       %{
         client: client,
         transport: transport,
         store: store
       } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, request, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(request)

    send(client, incoming(transport, hd(segmented_complex_ack(0))))
    assert_receive {:fake_transport_send, @dest, %APDU.SegmentACK{invoke_id: 0}, _opts}
    assert map_size(:sys.get_state(store).sequences) == 1

    deliver(client, @dest, ApduFactory.simple_ack(0), transport)

    assert {:error, :invalid_apdu_in_this_state} = Task.await(task)

    assert_receive {:fake_transport_send, @dest,
                    %APDU.Abort{
                      sent_by_server: false,
                      invoke_id: 0,
                      reason: :invalid_apdu_in_this_state
                    }, _opts}

    sync(client)
    assert :sys.get_state(client).apdu_timers == %{}
    assert :sys.get_state(store).sequences == %{}
    refute_received {:fake_transport_send, @dest, _, _opts}

    next_task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, request, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(request)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(next_task)
  end

  test "a separate store restart reports a local error and releases the invoke ID without retrying",
       %{
         transport: transport,
         opts: opts
       } do
    store_name = :client_coverage_restarting_store
    store_opts = [name: store_name, apdu_timeout: 60_000, apdu_retries: 1]

    {:ok, supervisor} =
      Supervisor.start_link([{SegmentsStore, store_opts}], strategy: :one_for_one)

    store = GenServer.whereis(store_name)
    {:ok, client} = Client.start_link(Keyword.put(opts, :segments_store, store_name))
    request_key = {@dest, nil, 0}

    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, request, _opts}
    assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(request)
    request_timer = :sys.get_state(client).apdu_timers[request_key].timer

    send(client, incoming(transport, hd(segmented_complex_ack(0))))
    assert_receive {:fake_transport_send, @dest, %APDU.SegmentACK{invoke_id: 0}, _opts}

    assert %{timer: nil, response_endpoint: %SegmentationEndpoint{}} =
             :sys.get_state(client).apdu_timers[request_key]

    assert map_size(:sys.get_state(store).sequences) == 1
    assert :ok = Supervisor.terminate_child(supervisor, SegmentsStore)
    assert {:ok, restarted_store} = Supervisor.restart_child(supervisor, SegmentsStore)
    assert restarted_store != store

    assert {:ok, {:error, {:segments_store_down, :shutdown}}} = Task.yield(task, 1_000)

    send(client, {:timeout, request_timer, {:apdu_timer, request_key}})
    sync(client)
    assert :sys.get_state(client).apdu_timers == %{}
    refute_received {:fake_transport_send, @dest, ^request, _opts}

    next_task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, ^request, _opts}
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(next_task)
  end

  test "a synchronous store abort completes the pending segmented response", %{
    client: client,
    transport: transport,
    store: store
  } do
    assert :ok = SegmentsStore.configure(store, max_segments: 2)
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _, _}

    [first, second | _rest] = segmented_complex_ack(0)
    send(client, incoming(transport, first))
    assert_receive {:fake_transport_send, @dest, %APDU.SegmentACK{}, _}

    send(client, incoming(transport, second))
    assert_receive {:fake_transport_send, @dest, %APDU.Abort{reason: :buffer_overflow}, _}

    assert {:error, :too_many_segments} = Task.await(task)
    assert :sys.get_state(client).apdu_timers == %{}
  end

  test "an unrelated segmented request leaves a confirmed send usable", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _, _}
    sync(client)

    send(client, incoming(transport, hd(segmented_request())))
    sync(client)
    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{}} = Task.await(task)
  end

  test "routed segmented receives are stored with window size 1", %{
    client: client,
    transport: transport
  } do
    assert :ok = Client.configure(client, segmented_rcv_window_overwrite: true)
    [first | _remaining_segments] = segmented_request(window: 4)
    source = {:routed, @dest}

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, source,
       {:apdu, :original_unicast, NPCI.new([]), IO.iodata_to_binary(first)}, transport}
    )

    sync(client)

    assert_received {:fake_transport_send, ^source, %APDU.SegmentACK{actual_window_size: 1},
                     _opts}
  end

  test "a segmented sequence that the store rejects is not delivered", %{
    client: client,
    transport: transport
  } do
    segments = segmented_request()
    send(client, incoming(transport, List.last(segments)))
    sync(client)

    assert_received {:fake_transport_send, @dest,
                     %APDU.Abort{reason: :invalid_apdu_in_this_state}, _opts}

    refute_receive {:bacnet_client, _, _, _, _}, 30
  end

  test "invalid apdu data is dropped", %{client: client, transport: transport} do
    send(client, incoming(transport, <<0xF0, 0x00>>))
    refute_receive {:bacnet_client, _, _, _, _}, 30
    refute_received {:fake_transport_send, _, _, _}
    assert {FakeTransport, ^transport, ^transport} = Client.get_transport(client)
  end

  test "no listener reject is skipped when the transport send fails", %{
    transport: transport,
    segmentator: segmentator,
    store: store
  } do
    assert :ok = FakeTransport.set_send_result(transport, {:error, :down})

    {:ok, client} =
      Client.start_link(
        transport: {FakeTransport, transport},
        segmentator: segmentator,
        segments_store: store,
        apdu_timeout: 60_000
      )

    raw = IO.iodata_to_binary(EncoderProtocol.encode(ApduFactory.read_property(invoke_id: 1)))
    send(client, incoming(transport, raw, NPCI.new(expects_reply: true)))
    sync(client)
    assert {FakeTransport, ^transport, ^transport} = Client.get_transport(client)
    assert_receive {:fake_transport_send, @dest, _failed_reject, failed_opts}
    assert failed_opts[:destination] == nil

    assert :ok = FakeTransport.set_send_result(transport, :ok)
    source = %NpciTarget{net: 2, address: <<15>>}

    send(
      client,
      incoming(transport, raw, NPCI.new(expects_reply: true, source: source))
    )

    sync(client)
    assert_received {:fake_transport_send, @dest, reject, opts}
    assert {:ok, %APDU.Reject{invoke_id: 1, reason: :other}} = APDU.decode(reject)
    assert opts[:destination] == source
  end

  test "a 50-byte peer APDU limit includes segment headers without routing", %{
    client: client,
    transport: transport
  } do
    assert :ok =
             Client.send(client, @dest, large_ack(),
               max_apdu_length: 50,
               max_segments: 16,
               segmentation_supported: :segmented_both
             )

    segments = collect_outgoing_segments(client, transport)
    assert length(segments) == 2
    assert Enum.max(Enum.map(segments, &IO.iodata_length/1)) == 50
    assert Enum.all?(segments, &(IO.iodata_length(&1) <= 50))
  end

  test "a 50-byte peer APDU limit includes segment headers with routing", %{
    client: client,
    transport: transport
  } do
    assert :ok =
             Client.send(client, @dest, large_ack(),
               source: %NpciTarget{net: 1, address: <<1>>},
               destination: %NpciTarget{net: 2, address: <<2>>},
               max_apdu_length: 50,
               max_segments: 16,
               segmentation_supported: :segmented_both
             )

    segments = collect_outgoing_segments(client, transport)
    assert length(segments) == 2
    assert Enum.max(Enum.map(segments, &IO.iodata_length/1)) == 50
    assert Enum.all?(segments, &(IO.iodata_length(&1) <= 50))
  end

  test "an APDU exactly at the peer limit stays unsegmented", %{client: client} do
    ack = ApduFactory.complex_ack(0, octet_string: :binary.copy(<<7>>, 45))
    assert :ok = Client.send(client, @dest, ack, max_apdu_length: 50)
    assert_receive {:fake_transport_send, @dest, bytes, _opts}
    assert IO.iodata_length(bytes) == 50
    assert {:ok, ^ack} = APDU.decode(IO.iodata_to_binary(bytes))
  end

  test "interleaved routed segmented responses with the same invoke ID complete independently", %{
    client: client,
    transport: transport,
    store: store
  } do
    targets = for net <- [10, 20], do: %NpciTarget{net: net, address: <<7>>}

    tasks =
      for target <- targets do
        task =
          Task.async(fn ->
            Client.send(client, @dest, ApduFactory.read_property(),
              destination: target,
              npci_id: target
            )
          end)

        assert_receive {:fake_transport_send, @dest, raw, _opts}
        assert {:ok, %APDU.ConfirmedServiceRequest{invoke_id: 0}} = APDU.decode(raw)
        {target, task}
      end

    [first | rest] = segmented_complex_ack(0)

    for target <- targets do
      send(client, incoming(transport, first, NPCI.new(source: target)))
      sync(client)
      assert_receive {:fake_transport_send, @dest, %APDU.SegmentACK{sequence_number: 0}, opts}
      assert opts[:destination] == target
    end

    assert map_size(:sys.get_state(store).sequences) == 2

    for raw <- rest, target <- Enum.reverse(targets) do
      send(client, incoming(transport, raw, NPCI.new(source: target)))
      sync(client)
    end

    for {_target, task} <- tasks do
      assert {:ok, %APDU.ComplexACK{invoke_id: 0}} = Task.await(task)
    end

    assert :sys.get_state(store).sequences == %{}
  end

  test "shared segmentation components keep routed outgoing requests and callbacks separate", %{
    client: client,
    transport: transport,
    segmentator: segmentator
  } do
    targets = for net <- [10, 20], do: %NpciTarget{net: net, address: <<7>>}

    tasks =
      for target <- targets do
        task =
          Task.async(fn ->
            Client.send(client, @dest, long_confirmed_request(),
              destination: target,
              npci_id: target,
              max_apdu_length: 50,
              max_segments: 16,
              segmentation_supported: :segmented_both
            )
          end)

        assert_receive {:fake_transport_send, @dest, raw, _opts}
        assert {:incomplete, %{invoke_id: 0}} = APDU.decode(IO.iodata_to_binary(raw))
        {target, task}
      end

    sequences = :sys.get_state(segmentator).sequences
    assert map_size(sequences) == 2

    for target <- targets do
      endpoint = SegmentationEndpoint.new(FakeTransport, transport, @dest, destination: target)

      assert sequences[{endpoint, :requester, 0}].callback_msg ==
               {:apdu_timer_setup, endpoint, :requester, {@dest, target, 0}}
    end

    [sequence | _remaining_sequences] = Map.values(sequences)
    last = map_size(sequence.segments) - 1

    for number <- 0..last, target <- targets do
      deliver(
        client,
        @dest,
        ApduFactory.segment_ack(0,
          sent_by_server: true,
          sequence_number: number,
          actual_window_size: 1
        ),
        transport,
        NPCI.new(source: target)
      )

      sync(client)

      if number < last do
        assert_receive {:fake_transport_send, @dest, raw, opts}
        assert {:incomplete, segment} = APDU.decode(IO.iodata_to_binary(raw))
        assert segment.sequence_number == number + 1
        assert opts[:destination] == target
        assert :sys.get_state(client).apdu_timers[{@dest, target, 0}].timer == nil
      else
        # The completion callback queues behind the frame that produced it.
        sync(client)
        assert :sys.get_state(client).apdu_timers[{@dest, target, 0}].timer != nil
      end
    end

    for target <- targets do
      deliver(client, @dest, ApduFactory.simple_ack(0), transport, NPCI.new(source: target))
    end

    for {_target, task} <- tasks do
      assert {:ok, %APDU.SimpleACK{invoke_id: 0}} = Task.await(task)
    end

    assert :sys.get_state(segmentator).sequences == %{}
  end

  test "segmented responses on shared components accept ACKs without subscribers", %{
    client: client,
    transport: transport,
    segmentator: segmentator,
    opts: opts
  } do
    other_portal = start_supervised!({FakeTransport, owner: self()})

    other_client =
      start_supervised!({Client, Keyword.put(opts, :transport, {FakeTransport, other_portal})})

    target = %NpciTarget{net: 10, address: <<7>>}

    for {sender, portal} <- [{client, transport}, {other_client, other_portal}] do
      assert :ok = Client.unsubscribe(sender, self())

      assert :ok =
               Client.send(sender, @dest, large_ack(),
                 destination: target,
                 segmentation_supported: :segmented_both,
                 max_apdu_length: 50,
                 max_segments: 16
               )

      assert_receive {:fake_transport_send, @dest, _raw, _opts}
      assert :sys.get_state(sender).apdu_timers == %{}
      endpoint = SegmentationEndpoint.new(FakeTransport, portal, @dest, destination: target)
      assert Map.has_key?(:sys.get_state(segmentator).sequences, {endpoint, :responder, 1})
    end

    assert map_size(:sys.get_state(segmentator).sequences) == 2

    for {sender, portal} <- [{client, transport}, {other_client, other_portal}] do
      endpoint = SegmentationEndpoint.new(FakeTransport, portal, @dest, destination: target)
      sequence = :sys.get_state(segmentator).sequences[{endpoint, :responder, 1}]
      last = map_size(sequence.segments) - 1

      for number <- 0..last do
        deliver(
          sender,
          @dest,
          ApduFactory.segment_ack(1, sequence_number: number, actual_window_size: 1),
          portal,
          NPCI.new(source: target)
        )

        sync(sender)

        if number < last do
          assert_receive {:fake_transport_send, @dest, raw, opts}
          assert {:incomplete, segment} = APDU.decode(IO.iodata_to_binary(raw))
          assert segment.sequence_number == number + 1
          assert opts[:destination] == target
        end
      end

      refute Map.has_key?(:sys.get_state(segmentator).sequences, {endpoint, :responder, 1})
    end

    assert :sys.get_state(segmentator).sequences == %{}
  end

  test "client cancellation scopes all terminal APDUs even without subscribers", %{
    client: client,
    transport: transport,
    segmentator: segmentator,
    store: store
  } do
    assert :ok = Client.unsubscribe(client, self())
    targets = for net <- [10, 20], do: %NpciTarget{net: net, address: <<7>>}

    endpoints =
      for target <- targets,
          do: SegmentationEndpoint.new(FakeTransport, transport, @dest, destination: target)

    [selected, other] = endpoints

    for canceller <- [
          ApduFactory.abort(70),
          ApduFactory.reject(70),
          ApduFactory.simple_ack(70),
          %APDU.Error{
            invoke_id: 70,
            service: :read_property,
            class: :device,
            code: :operational_problem,
            payload: []
          }
        ] do
      assert {:incomplete, first} =
               APDU.decode(IO.iodata_to_binary(hd(segmented_complex_ack(70))))

      for endpoint <- endpoints do
        assert :incomplete =
                 SegmentsStore.segment(store, first, FakeTransport, transport, @dest,
                   destination: endpoint.npci
                 )

        assert :ok =
                 Segmentator.create_sequence(
                   segmentator,
                   {FakeTransport, transport, transport},
                   @dest,
                   %{
                     long_confirmed_request()
                     | invoke_id: 70,
                       sequence_number: 0,
                       proposed_window_size: 1
                   },
                   50,
                   16,
                   destination: endpoint.npci
                 )
      end

      deliver(client, @dest, canceller, transport, NPCI.new(source: selected.npci))
      sync(client)
      assert :ok = SegmentsStore.configure(store, [])
      assert Map.keys(:sys.get_state(store).sequences) == [{other, :requester, 70}]

      unless is_struct(canceller, APDU.SimpleACK) do
        refute Map.has_key?(:sys.get_state(segmentator).sequences, {selected, :requester, 70})
      end

      # Reset both components before the next APDU variant.
      for endpoint <- endpoints do
        SegmentsStore.cancel(store, endpoint, 70)
        Segmentator.handle_apdu(segmentator, endpoint, ApduFactory.abort(70))
      end
    end
  end

  test "forwarded and direct segments and control APDUs identify the same originating peer", %{
    client: client,
    transport: transport,
    store: store,
    segmentator: segmentator
  } do
    forwarded = %BvlcForwardedNPDU{originating_ip: {10, 1, 2, 3}, originating_port: 47_808}
    origin = {forwarded.originating_ip, forwarded.originating_port}
    target = %NpciTarget{net: 10, address: <<7>>}
    npci = NPCI.new(source: target)
    [first | rest] = segmented_complex_ack(71)

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, :bbmd,
       {:apdu, forwarded, npci, IO.iodata_to_binary(first)}, transport}
    )

    sync(client)
    assert_receive {:fake_transport_send, ^origin, %APDU.SegmentACK{}, opts}
    assert opts[:destination] == target
    endpoint = SegmentationEndpoint.new(FakeTransport, transport, origin, destination: target)
    assert Map.has_key?(:sys.get_state(store).sequences, {endpoint, :requester, 71})

    for raw <- rest do
      send(client, incoming_from(transport, origin, raw, npci))
      sync(client)
    end

    assert :sys.get_state(store).sequences == %{}
    assert_receive {:bacnet_client, nil, %APDU.ComplexACK{invoke_id: 71}, _, ^client}

    # Outgoing creation uses the origin, while its ACK can arrive through the BBMD.
    assert :ok =
             Client.send(client, origin, large_ack(),
               destination: target,
               segmentation_supported: :segmented_both,
               max_apdu_length: 50,
               max_segments: 16
             )

    sequence = :sys.get_state(segmentator).sequences[{endpoint, :responder, 1}]

    for number <- 0..(map_size(sequence.segments) - 1) do
      assert_receive {:fake_transport_send, ^origin, bytes, _opts}
                     when is_binary(bytes) or is_list(bytes)

      assert {:incomplete, %{sequence_number: ^number}} =
               APDU.decode(IO.iodata_to_binary(bytes))

      raw =
        EncoderProtocol.encode(
          ApduFactory.segment_ack(1, sequence_number: number, actual_window_size: 1)
        )

      send(
        client,
        {:bacnet_transport, {:test, FakeTransport}, :bbmd,
         {:apdu, forwarded, npci, IO.iodata_to_binary(raw)}, transport}
      )

      sync(client)
    end

    assert :sys.get_state(segmentator).sequences == %{}
  end

  test "segmentation callbacks from another endpoint do not change a client timer", %{
    client: client,
    transport: transport
  } do
    task = Task.async(fn -> Client.send(client, @dest, ApduFactory.read_property()) end)
    assert_receive {:fake_transport_send, @dest, _raw, _opts}
    sync(client)
    timers = :sys.get_state(client).apdu_timers
    endpoint = SegmentationEndpoint.new(FakeTransport, transport, @dest)

    for wrong <- [
          %{endpoint | portal: self()},
          %{endpoint | transport_module: Limited},
          %{endpoint | npci: %NpciTarget{net: 20, address: <<7>>}},
          %{endpoint | address: :other}
        ] do
      send(client, {:timeout, {:apdu_timer_setup, wrong, :requester, {@dest, nil, 0}}})
      sync(client)
      assert :sys.get_state(client).apdu_timers == timers
    end

    deliver(client, @dest, ApduFactory.simple_ack(0), transport)
    assert {:ok, %APDU.SimpleACK{}} = Task.await(task)
  end

  defp collect_outgoing_segments(client, transport, next_sequence \\ 0) do
    assert_receive {:fake_transport_send, @dest, bytes, opts}, 1_000
    assert {:incomplete, segment} = APDU.decode(IO.iodata_to_binary(bytes))
    assert segment.sequence_number == next_sequence

    deliver(
      client,
      @dest,
      ApduFactory.segment_ack(segment.invoke_id,
        sent_by_server: segment.server,
        sequence_number: next_sequence,
        actual_window_size: 1
      ),
      transport,
      NPCI.new(source: SegmentationEndpoint.new(FakeTransport, transport, @dest, opts).npci)
    )

    if segment.more_follows do
      [bytes | collect_outgoing_segments(client, transport, next_sequence + 1)]
    else
      sync(client)
      [bytes]
    end
  end

  defp long_confirmed_request() do
    {:ok, value} = Encoding.create({:octet_string, :binary.copy(<<7>>, 80)})

    {:ok, request} =
      WriteProperty.to_apdu(
        %WriteProperty{
          object_identifier: %ObjectIdentifier{type: :analog_input, instance: 1},
          property_identifier: :present_value,
          property_array_index: nil,
          property_value: value,
          priority: nil
        },
        []
      )

    request
  end

  defp large_unconfirmed_request() do
    %APDU.UnconfirmedServiceRequest{
      service: :unconfirmed_private_transfer,
      parameters: [
        tagged: {0, <<25>>, 1},
        tagged: {1, <<8>>, 1},
        constructed: {2, [octet_string: :binary.copy(<<1>>, 600)], 0}
      ]
    }
  end

  defp large_ack() do
    %{
      ApduFactory.complex_ack(1)
      | payload: [{:octet_string, :binary.copy(<<7>>, 80)}],
        sequence_number: 0,
        proposed_window_size: 4
    }
  end

  defp segmented_complex_ack(invoke_id) do
    ack = %{
      ApduFactory.complex_ack(invoke_id, [
        {:unsigned_integer, 1},
        {:unsigned_integer, 2},
        {:unsigned_integer, 3},
        {:octet_string, :binary.copy(<<9>>, 12)}
      ])
      | sequence_number: 0,
        proposed_window_size: 1
    }

    EncoderProtocol.encode_segmented(ack, 9)
  end

  defp segmented_request(opts \\ []) do
    window = Keyword.get(opts, :window, 1)

    request = %{
      ApduFactory.read_property(invoke_id: 9)
      | sequence_number: 0,
        proposed_window_size: window,
        parameters: ApduFactory.read_property().parameters
    }

    EncoderProtocol.encode_segmented(request, 12)
  end

  defp incoming(portal, raw, npci \\ NPCI.new([])) do
    {:bacnet_transport, {:test, FakeTransport}, @dest,
     {:apdu, :original_unicast, npci, IO.iodata_to_binary(raw)}, portal}
  end

  defp fire_apdu_timer(client, key) do
    timer = :sys.get_state(client).apdu_timers[key].timer
    Process.cancel_timer(timer)
    send(client, {:timeout, timer, {:apdu_timer, key}})
  end

  defp deliver(client, source, apdu, portal, npci \\ NPCI.new([])) do
    send(client, incoming_from(portal, source, EncoderProtocol.encode(apdu), npci))
  end

  defp incoming_from(portal, source, raw, npci) do
    {:bacnet_transport, {:bacnet_ipv4, FakeTransport}, source,
     {:apdu, :original_unicast, npci, IO.iodata_to_binary(raw)}, portal}
  end

  defp deliver_request(client, portal, invoke_id) do
    raw =
      IO.iodata_to_binary(EncoderProtocol.encode(ApduFactory.read_property(invoke_id: invoke_id)))

    send(
      client,
      {:bacnet_transport, {:test, FakeTransport}, @dest,
       {:apdu, :original_unicast, NPCI.new(expects_reply: true), raw}, portal}
    )

    sync(client)

    assert_received {:bacnet_client, ref, %APDU.ConfirmedServiceRequest{invoke_id: ^invoke_id}, _,
                     ^client}

    ref
  end

  # The client handles incoming frames and sends notifications in its own process.
  # A call from the frame sender is a barrier before inspecting the test mailbox.
  defp sync(client), do: Client.get_transport(client)
end
