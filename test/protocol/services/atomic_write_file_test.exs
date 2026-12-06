defmodule BACnet.Test.Protocol.Services.AtomicWriteFile do
  alias BACnet.Protocol.APDU
  alias BACnet.Protocol.APDU.ConfirmedServiceRequest
  alias BACnet.Protocol.ObjectIdentifier
  alias BACnet.Protocol.Services.AtomicWriteFile
  alias BACnet.Protocol.Services.Protocol, as: ServicesProtocol

  use ExUnit.Case, async: true

  @moduletag :apdu
  @moduletag :service

  doctest AtomicWriteFile

  test "get name" do
    assert :atomic_write_file == AtomicWriteFile.get_name()
  end

  test "is confirmed" do
    assert true == AtomicWriteFile.confirmed?()
  end

  test "decoding AtomicWriteFile stream access" do
    assert {:ok,
            %AtomicWriteFile{
              object_identifier: %ObjectIdentifier{
                instance: 154,
                type: :file
              },
              stream_access: true,
              start_position: 440,
              data: "SCHEDULE 0,SCHEDULE 0,\r\n"
            }} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{
                   instance: 154,
                   type: :file
                 },
                 constructed:
                   {0,
                    [
                      signed_integer: 440,
                      octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n"
                    ], 0}
               ]
             })
  end

  test "decoding AtomicWriteFile record access" do
    assert {:ok,
            %AtomicWriteFile{
              object_identifier: %ObjectIdentifier{
                instance: 154,
                type: :file
              },
              stream_access: false,
              start_position: 40,
              data: ["SCHEDULE 0,SCHEDULE 0,\r\n", "SCHEDULE 6,SCHEDULE 5,\r\n"]
            }} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{
                   instance: 154,
                   type: :file
                 },
                 constructed:
                   {1,
                    [
                      signed_integer: 40,
                      unsigned_integer: 2,
                      octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n",
                      octet_string: "SCHEDULE 6,SCHEDULE 5,\r\n"
                    ], 0}
               ]
             })
  end

  test "decoding and encoding AtomicWriteFile with zero records" do
    raw = <<0x02, 0x25, 0x01, 0x07, 0xC4, 0x02, 0x80, 0x00, 154, 0x1E, 0x31, 40, 0x21, 0, 0x1F>>

    service = %AtomicWriteFile{
      object_identifier: %ObjectIdentifier{type: :file, instance: 154},
      stream_access: false,
      start_position: 40,
      data: []
    }

    assert {:ok, %ConfirmedServiceRequest{} = request} = APDU.decode(raw)
    assert {:ok, ^service} = AtomicWriteFile.from_apdu(request)

    assert {:ok, request} = AtomicWriteFile.to_apdu(service, invoke_id: 1, max_segments: 4)
    assert {:ok, encoded} = ConfirmedServiceRequest.encode(request)
    assert IO.iodata_to_binary(encoded) == raw
  end

  test "decoding AtomicWriteFile rejects a record count that differs from the data" do
    assert {:error, :invalid_record_count} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{type: :file, instance: 154},
                 constructed: {1, [signed_integer: 40, unsigned_integer: 2, octet_string: "a"], 0}
               ]
             })
  end

  test "decoding AtomicWriteFile rejects a record encoded with a non-octet-string tag" do
    assert {:error, :invalid_data} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{type: :file, instance: 154},
                 constructed:
                   {1, [signed_integer: 40, unsigned_integer: 1, character_string: "a"], 0}
               ]
             })
  end

  test "decoding AtomicWriteFile invalid missing pattern" do
    assert {:error, :invalid_request_parameters} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{
                   instance: 550,
                   type: :file
                 }
               ]
             })
  end

  test "decoding AtomicWriteFile invalid APDU" do
    assert {:error, :invalid_request} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_read_file,
               parameters: []
             })
  end

  test "decoding AtomicWriteFile invalid object stream access" do
    assert {:error, :invalid_request_parameters} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{
                   instance: 550,
                   type: :device
                 },
                 constructed:
                   {0,
                    [
                      signed_integer: 440,
                      octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n"
                    ], 0}
               ]
             })
  end

  test "decoding AtomicWriteFile invalid object record access" do
    assert {:error, :invalid_request_parameters} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{
                   instance: 550,
                   type: :device
                 },
                 constructed:
                   {1,
                    [
                      signed_integer: 40,
                      unsigned_integer: 2,
                      octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n",
                      octet_string: "SCHEDULE 6,SCHEDULE 5,\r\n"
                    ], 0}
               ]
             })
  end

  test "decoding AtomicWriteFile invalid access" do
    assert {:error, :invalid_request_parameters} =
             AtomicWriteFile.from_apdu(%ConfirmedServiceRequest{
               segmented_response_accepted: true,
               max_apdu: 1476,
               max_segments: 4,
               invoke_id: 1,
               sequence_number: nil,
               proposed_window_size: nil,
               service: :atomic_write_file,
               parameters: [
                 object_identifier: %ObjectIdentifier{
                   instance: 550,
                   type: :file
                 },
                 constructed:
                   {2,
                    [
                      signed_integer: 440,
                      octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n"
                    ], 0}
               ]
             })
  end

  test "encoding AtomicWriteFile stream access" do
    assert {:ok,
            %ConfirmedServiceRequest{
              segmented_response_accepted: true,
              max_apdu: 1476,
              max_segments: 4,
              invoke_id: 1,
              sequence_number: nil,
              proposed_window_size: nil,
              service: :atomic_write_file,
              parameters: [
                object_identifier: %ObjectIdentifier{
                  instance: 154,
                  type: :file
                },
                constructed:
                  {0,
                   [
                     signed_integer: 440,
                     octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n"
                   ], 0}
              ]
            }} =
             AtomicWriteFile.to_apdu(
               %AtomicWriteFile{
                 object_identifier: %ObjectIdentifier{
                   instance: 154,
                   type: :file
                 },
                 stream_access: true,
                 start_position: 440,
                 data: "SCHEDULE 0,SCHEDULE 0,\r\n"
               },
               invoke_id: 1,
               max_segments: 4
             )
  end

  test "encoding AtomicWriteFile record access" do
    assert {:ok,
            %ConfirmedServiceRequest{
              segmented_response_accepted: true,
              max_apdu: 1476,
              max_segments: 4,
              invoke_id: 1,
              sequence_number: nil,
              proposed_window_size: nil,
              service: :atomic_write_file,
              parameters: [
                object_identifier: %ObjectIdentifier{
                  instance: 154,
                  type: :file
                },
                constructed:
                  {1,
                   [
                     signed_integer: 40,
                     unsigned_integer: 2,
                     octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n",
                     octet_string: "SCHEDULE 6,SCHEDULE 5,\r\n"
                   ], 0}
              ]
            }} =
             AtomicWriteFile.to_apdu(
               %AtomicWriteFile{
                 object_identifier: %ObjectIdentifier{
                   instance: 154,
                   type: :file
                 },
                 stream_access: false,
                 start_position: 40,
                 data: ["SCHEDULE 0,SCHEDULE 0,\r\n", "SCHEDULE 6,SCHEDULE 5,\r\n"]
               },
               invoke_id: 1,
               max_segments: 4
             )
  end

  test "encoding AtomicWriteFile rejects a non-file object identifier for stream access" do
    assert_raise FunctionClauseError, fn ->
      AtomicWriteFile.to_apdu(
        %AtomicWriteFile{
          object_identifier: %ObjectIdentifier{type: :device, instance: 1},
          stream_access: true,
          start_position: 0,
          data: "a"
        },
        []
      )
    end
  end

  test "encoding AtomicWriteFile rejects a non-file object identifier for record access" do
    assert_raise FunctionClauseError, fn ->
      AtomicWriteFile.to_apdu(
        %AtomicWriteFile{
          object_identifier: %ObjectIdentifier{type: :device, instance: 1},
          stream_access: false,
          start_position: 0,
          data: ["a"]
        },
        []
      )
    end
  end

  test "encoding AtomicWriteFile preserves segmented_response_accepted=false" do
    service = %AtomicWriteFile{
      object_identifier: %ObjectIdentifier{type: :file, instance: 1},
      stream_access: true,
      start_position: 0,
      data: <<7>>
    }

    assert {:ok, %ConfirmedServiceRequest{segmented_response_accepted: false} = apdu} =
             AtomicWriteFile.to_apdu(service, segmented_response_accepted: false)

    assert {:ok, ^apdu} =
             ServicesProtocol.to_apdu(service, segmented_response_accepted: false)
  end

  test "protocol implementation get name" do
    assert :atomic_write_file ==
             ServicesProtocol.get_name(%AtomicWriteFile{
               object_identifier: %ObjectIdentifier{
                 instance: 154,
                 type: :file
               },
               stream_access: true,
               start_position: 440,
               data: "SCHEDULE 0,SCHEDULE 0,\r\n"
             })
  end

  test "protocol implementation is confirmed" do
    assert true ==
             ServicesProtocol.confirmed?(%AtomicWriteFile{
               object_identifier: %ObjectIdentifier{
                 instance: 154,
                 type: :file
               },
               stream_access: true,
               start_position: 440,
               data: "SCHEDULE 0,SCHEDULE 0,\r\n"
             })
  end

  test "protocol implementation to APDU" do
    assert {:ok,
            %ConfirmedServiceRequest{
              segmented_response_accepted: true,
              max_apdu: 1476,
              max_segments: 4,
              invoke_id: 1,
              sequence_number: nil,
              proposed_window_size: nil,
              service: :atomic_write_file,
              parameters: [
                object_identifier: %ObjectIdentifier{
                  instance: 154,
                  type: :file
                },
                constructed:
                  {0,
                   [
                     signed_integer: 440,
                     octet_string: "SCHEDULE 0,SCHEDULE 0,\r\n"
                   ], 0}
              ]
            }} =
             ServicesProtocol.to_apdu(
               %AtomicWriteFile{
                 object_identifier: %ObjectIdentifier{
                   instance: 154,
                   type: :file
                 },
                 stream_access: true,
                 start_position: 440,
                 data: "SCHEDULE 0,SCHEDULE 0,\r\n"
               },
               invoke_id: 1,
               max_segments: 4
             )
  end
end
