defmodule BACnet.Protocol.EventAlgorithms.DoubleOutOfRangeTest do
  alias BACnet.Protocol.EventAlgorithms.DoubleOutOfRange
  alias BACnet.Protocol.EventParameters.DoubleOutOfRange, as: Params
  alias BACnet.Protocol.LimitEnable
  alias BACnet.Protocol.NotificationParameters.DoubleOutOfRange, as: Notify
  alias BACnet.Protocol.StatusFlags

  use ExUnit.Case, async: true

  @moduletag :event_algorithms
  @moduletag :protocol_data_structures

  doctest DoubleOutOfRange

  test "assert tag number of event parameters is correct" do
    assert 14 = Params.get_tag_number()
  end

  test "create new state" do
    assert %DoubleOutOfRange{} =
             DoubleOutOfRange.new(
               3.0,
               %LimitEnable{low_limit_enable: true, high_limit_enable: true},
               %Params{
                 low_limit: -2.0,
                 high_limit: 7.0,
                 deadband: 2.0,
                 time_delay: 0,
                 time_delay_normal: nil
               }
             )
  end

  test "create new state fails for invalid monitored_value" do
    assert_raise FunctionClauseError, fn ->
      DoubleOutOfRange.new(
        0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )
    end
  end

  test "create new state fails for invalid params" do
    assert_raise FunctionClauseError, fn ->
      DoubleOutOfRange.new(
        0.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %{}
      )
    end
  end

  test "execute on same state stays normal" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)
    Process.sleep(1000)
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)
  end

  test "execute on state normal and update to high_limit (no time delay)" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    # Value is not greater than high limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not greater than high limit
    new_state = %{state | monitored_value: 7.0}

    assert {:no_event, %{current_state: :normal} = _state} = DoubleOutOfRange.execute(new_state)

    # Value is greater than high limit
    new_state2 = %{state | monitored_value: 7.1}

    assert {:event, %{current_state: :high_limit} = new_state2, event} =
             DoubleOutOfRange.execute(new_state2)

    assert {:no_event, %{current_state: :high_limit} = _state} =
             DoubleOutOfRange.execute(new_state2)

    assert %Notify{
             exceeding_value: 7.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state normal and stay on normal instead high_limit due to limit enable (no time delay)" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: false},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    # Value is not greater than high limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than high limit
    new_state = %{state | monitored_value: 7.1}

    assert {:no_event, %{current_state: :normal} = _state} = DoubleOutOfRange.execute(new_state)
  end

  test "execute on state normal and update to low_limit (no time delay)" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    # Value is not less than low limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not less than low limit
    new_state = %{state | monitored_value: -2.0}

    assert {:no_event, %{current_state: :normal} = _state} = DoubleOutOfRange.execute(new_state)

    # Value is less than low limit
    new_state2 = %{state | monitored_value: -2.1}

    assert {:event, %{current_state: :low_limit} = new_state2, event} =
             DoubleOutOfRange.execute(new_state2)

    assert {:no_event, %{current_state: :low_limit} = _state} =
             DoubleOutOfRange.execute(new_state2)

    assert %Notify{
             exceeding_value: -2.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state normal and stay on normal instead low_limit due to limit enable (no time delay)" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: false, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    # Value is not less than low limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is less than low limit
    new_state = %{state | monitored_value: -2.1}

    assert {:no_event, %{current_state: :normal} = _state} = DoubleOutOfRange.execute(new_state)
  end

  test "execute on state high_limit and update to normal (no time delay)" do
    state =
      DoubleOutOfRange.new(
        7.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :high_limit,
        last_value: 7.1
    }

    # Value is still on high_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not greater than high_limit, but still not below deadband
    new_state = %{state | monitored_value: 5.0}

    assert {:no_event, ^new_state} = DoubleOutOfRange.execute(new_state)

    # Value is not greater than high_limit and below deadband
    new_state2 = %{state | monitored_value: 4.9}

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state2)

    assert %Notify{
             exceeding_value: 4.9,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state high_limit and update to normal due to limit enable (no time delay)" do
    state =
      DoubleOutOfRange.new(
        7.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :high_limit,
        last_value: 7.1
    }

    # Value is still on high_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not greater than high_limit, but still not below deadband
    new_state = %{
      state
      | limit_enable: %LimitEnable{low_limit_enable: true, high_limit_enable: false}
    }

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 7.1,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state low_limit and update to normal (no time delay)" do
    state =
      DoubleOutOfRange.new(
        -2.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :low_limit,
        last_value: -2.1
    }

    # Value is still on low_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than low_limit, but still not above deadband
    new_state = %{state | monitored_value: +0.0}

    assert {:no_event, ^new_state} = DoubleOutOfRange.execute(new_state)

    # Value is greater than low_limit and above deadband
    new_state2 = %{state | monitored_value: 0.1}

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state2)

    assert %Notify{
             exceeding_value: 0.1,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state low_limit and update to normal due to limit enable (no time delay)" do
    state =
      DoubleOutOfRange.new(
        -2.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :low_limit,
        last_value: -2.1
    }

    # Value is still on low_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not greater than high_limit, but still not below deadband
    new_state = %{
      state
      | limit_enable: %LimitEnable{low_limit_enable: false, high_limit_enable: true}
    }

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: -2.1,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state high_limit and update to low_limit (no time delay)" do
    state =
      DoubleOutOfRange.new(
        7.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :high_limit,
        last_value: 7.1
    }

    # Value is still on high_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is less than low_limit
    new_state = %{state | monitored_value: -2.1}

    assert {:event, %{current_state: :low_limit} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: -2.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state low_limit and update to high_limit (no time delay)" do
    state =
      DoubleOutOfRange.new(
        -2.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :low_limit,
        last_value: -2.1
    }

    # Value is still on low_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than high_limit
    new_state2 = %{state | monitored_value: 7.1}

    assert {:event, %{current_state: :high_limit} = _state, event} =
             DoubleOutOfRange.execute(new_state2)

    assert %Notify{
             exceeding_value: 7.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state normal and update to high_limit (with time delay, no time delay normal)" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    # Value is not greater than high limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than high limit
    new_state = %{state | monitored_value: 7.1}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :normal} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_offnormal: DateTime.add(new_state.dt_offnormal, -1, :second)}

    assert {:event, %{current_state: :high_limit} = new_state, event} =
             DoubleOutOfRange.execute(new_state)

    assert {:no_event, %{current_state: :high_limit} = _state} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 7.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state normal and update to low_limit (with time delay, no time delay normal)" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    # Value is not less than low limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is less than low limit
    new_state = %{state | monitored_value: -2.1}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :normal} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_offnormal: DateTime.add(new_state.dt_offnormal, -1, :second)}

    assert {:event, %{current_state: :low_limit} = new_state, event} =
             DoubleOutOfRange.execute(new_state)

    assert {:no_event, %{current_state: :low_limit} = _state} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: -2.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state high_limit and update to normal (with time delay, no time delay normal)" do
    state =
      DoubleOutOfRange.new(
        7.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :high_limit,
        last_value: 7.1
    }

    # Value is still on high_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not greater than high_limit and below deadband
    new_state = %{state | monitored_value: 4.9}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :high_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_normal: DateTime.add(new_state.dt_normal, -1, :second)}

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 4.9,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state low_limit and update to normal (with time delay, no time delay normal)" do
    state =
      DoubleOutOfRange.new(
        -2.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :low_limit,
        last_value: -2.1
    }

    # Value is still on low_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than low_limit and above deadband
    new_state = %{state | monitored_value: 0.1}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :low_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_normal: DateTime.add(new_state.dt_normal, -1, :second)}

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 0.1,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state high_limit and update to low_limit (with time delay, no time delay normal)" do
    state =
      DoubleOutOfRange.new(
        7.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :high_limit,
        last_value: 7.1
    }

    # Value is still on high_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is less than low_limit
    new_state = %{state | monitored_value: -2.1}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :high_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_offnormal: DateTime.add(new_state.dt_offnormal, -1, :second)}

    assert {:event, %{current_state: :low_limit} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: -2.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "execute on state low_limit and update to high_limit (with time delay, no time delay normal)" do
    state =
      DoubleOutOfRange.new(
        -2.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    state = %{
      state
      | current_state: :low_limit,
        last_value: -2.1
    }

    # Value is still on low_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than high_limit
    new_state = %{state | monitored_value: 7.1}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :low_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_offnormal: DateTime.add(new_state.dt_offnormal, -1, :second)}

    assert {:event, %{current_state: :high_limit} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 7.1,
             status_flags: %StatusFlags{in_alarm: true},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state high_limit and update to normal (with time delay and time delay normal)" do
    state =
      DoubleOutOfRange.new(
        7.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: 2
        }
      )

    state = %{
      state
      | current_state: :high_limit,
        last_value: 7.1
    }

    # Value is still on high_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is not greater than high_limit and below deadband
    new_state = %{state | monitored_value: 4.9}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :high_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_normal: DateTime.add(new_state.dt_normal, -1, :second)}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :high_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_normal: DateTime.add(new_state.dt_normal, -1, :second)}

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 4.9,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: 7.0
           } = event
  end

  test "execute on state low_limit and update to normal (with time delay and time delay normal)" do
    state =
      DoubleOutOfRange.new(
        -2.1,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: 2
        }
      )

    state = %{
      state
      | current_state: :low_limit,
        last_value: -2.1
    }

    # Value is still on low_limit
    assert {:no_event, ^state} = DoubleOutOfRange.execute(state)

    # Value is greater than low_limit and above deadband
    new_state = %{state | monitored_value: 0.1}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :low_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_normal: DateTime.add(new_state.dt_normal, -1, :second)}

    # No event yet, time delay needs to pass
    assert {:delayed_event, %{current_state: :low_limit} = new_state} =
             DoubleOutOfRange.execute(new_state)

    # Manipulate time to skip having to do Process.sleep(...)
    new_state = %{new_state | dt_normal: DateTime.add(new_state.dt_normal, -1, :second)}

    assert {:event, %{current_state: :normal} = _state, event} =
             DoubleOutOfRange.execute(new_state)

    assert %Notify{
             exceeding_value: 0.1,
             status_flags: %StatusFlags{in_alarm: false},
             deadband: 2.0,
             exceeded_limit: -2.0
           } = event
  end

  test "update invalid params" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert_raise ArgumentError, fn -> DoubleOutOfRange.update(state, [:hello]) end
  end

  test "update unknown key" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert_raise ArgumentError, fn -> DoubleOutOfRange.update(state, hello: :there) end
  end

  test "update limit_enable" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    new_flags = %LimitEnable{low_limit_enable: true, high_limit_enable: false}

    assert %DoubleOutOfRange{limit_enable: ^new_flags} =
             DoubleOutOfRange.update(state, limit_enable: new_flags)
  end

  test "update limit_enable invalid value" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert_raise ArgumentError, fn -> DoubleOutOfRange.update(state, limit_enable: nil) end
  end

  test "update monitored_value" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert %DoubleOutOfRange{monitored_value: 6.9} =
             DoubleOutOfRange.update(state, monitored_value: 6.9)
  end

  test "update monitored_value invalid value" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert_raise ArgumentError, fn -> DoubleOutOfRange.update(state, monitored_value: false) end
  end

  test "update parameters" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    new_params = %Params{
      low_limit: 1.0,
      high_limit: 3.0,
      deadband: 5.0,
      time_delay: 15,
      time_delay_normal: 5
    }

    assert %DoubleOutOfRange{parameters: ^new_params} =
             DoubleOutOfRange.update(state, parameters: new_params)
  end

  test "update parameters invalid value" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert_raise ArgumentError, fn -> DoubleOutOfRange.update(state, parameters: nil) end
  end

  test "update status_flags" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    new_flags = %StatusFlags{
      in_alarm: true,
      fault: false,
      out_of_service: true,
      overridden: false
    }

    assert %DoubleOutOfRange{status_flags: ^new_flags} =
             DoubleOutOfRange.update(state, status_flags: new_flags)
  end

  test "update status_flags invalid value" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 0,
          time_delay_normal: nil
        }
      )

    assert_raise ArgumentError, fn -> DoubleOutOfRange.update(state, status_flags: nil) end
  end

  @recovery_now ~U[2026-01-01 12:00:00Z]
  @recovery_delay 10

  describe "recovery with a disabled limit" do
    test "returns immediately from high_limit when the high limit is disabled" do
      alarm = enter_limit_alarm(11.0, :high_limit)
      limit_enable = %{alarm.limit_enable | high_limit_enable: false}

      assert {:event, %{current_state: :normal, dt_normal: nil},
              %Notify{exceeded_limit: 10.0, status_flags: %StatusFlags{in_alarm: false}}} =
               alarm
               |> DoubleOutOfRange.update(limit_enable: limit_enable)
               |> DoubleOutOfRange.execute(@recovery_now)
    end

    test "returns immediately from low_limit when the low limit is disabled" do
      alarm = enter_limit_alarm(-1.0, :low_limit)
      limit_enable = %{alarm.limit_enable | low_limit_enable: false}

      assert {:event, %{current_state: :normal, dt_normal: nil},
              %Notify{exceeded_limit: +0.0, status_flags: %StatusFlags{in_alarm: false}}} =
               alarm
               |> DoubleOutOfRange.update(limit_enable: limit_enable)
               |> DoubleOutOfRange.execute(@recovery_now)
    end

    test "evaluates the low limit on the next call after disabling the high limit" do
      alarm = enter_limit_alarm(11.0, :high_limit)
      limit_enable = %{alarm.limit_enable | high_limit_enable: false}

      assert {:event, %{current_state: :normal} = normal, _notification} =
               alarm
               |> DoubleOutOfRange.update(limit_enable: limit_enable, monitored_value: -1.0)
               |> DoubleOutOfRange.execute(@recovery_now)

      assert {:event, %{current_state: :low_limit}, %{status_flags: %{in_alarm: true}}} =
               DoubleOutOfRange.execute(normal, @recovery_now)
    end

    test "evaluates the high limit on the next call after disabling the low limit" do
      alarm = enter_limit_alarm(-1.0, :low_limit)
      limit_enable = %{alarm.limit_enable | low_limit_enable: false}

      assert {:event, %{current_state: :normal} = normal, _notification} =
               alarm
               |> DoubleOutOfRange.update(limit_enable: limit_enable, monitored_value: 11.0)
               |> DoubleOutOfRange.execute(@recovery_now)

      assert {:event, %{current_state: :high_limit}, %{status_flags: %{in_alarm: true}}} =
               DoubleOutOfRange.execute(normal, @recovery_now)
    end

    test "returns from high_limit after the normal delay below the disabled low limit" do
      alarm = enter_limit_alarm(11.0, :high_limit)
      limit_enable = %{alarm.limit_enable | low_limit_enable: false}
      deadline = DateTime.add(@recovery_now, @recovery_delay, :second)

      assert {:delayed_event, %{dt_normal: ^deadline} = pending} =
               alarm
               |> DoubleOutOfRange.update(limit_enable: limit_enable, monitored_value: -1.0)
               |> DoubleOutOfRange.execute(@recovery_now)

      assert {:delayed_event, ^pending} =
               DoubleOutOfRange.execute(pending, DateTime.add(deadline, -1, :second))

      assert {:event, %{current_state: :normal, dt_normal: nil},
              %Notify{exceeded_limit: 10.0, status_flags: %StatusFlags{in_alarm: false}}} =
               DoubleOutOfRange.execute(pending, deadline)
    end

    test "returns from low_limit after the normal delay above the disabled high limit" do
      alarm = enter_limit_alarm(-1.0, :low_limit)
      limit_enable = %{alarm.limit_enable | high_limit_enable: false}
      deadline = DateTime.add(@recovery_now, @recovery_delay, :second)

      assert {:delayed_event, %{dt_normal: ^deadline} = pending} =
               alarm
               |> DoubleOutOfRange.update(limit_enable: limit_enable, monitored_value: 11.0)
               |> DoubleOutOfRange.execute(@recovery_now)

      assert {:delayed_event, ^pending} =
               DoubleOutOfRange.execute(pending, DateTime.add(deadline, -1, :second))

      assert {:event, %{current_state: :normal, dt_normal: nil},
              %Notify{exceeded_limit: +0.0, status_flags: %StatusFlags{in_alarm: false}}} =
               DoubleOutOfRange.execute(pending, deadline)
    end
  end

  defp enter_limit_alarm(monitored_value, event_state) do
    parameters = %Params{
      low_limit: 0.0,
      high_limit: 10.0,
      deadband: 1.0,
      time_delay: 0,
      time_delay_normal: @recovery_delay
    }

    limit_enable = %LimitEnable{low_limit_enable: true, high_limit_enable: true}

    assert {:event, %{current_state: ^event_state} = alarm, _notification} =
             monitored_value
             |> DoubleOutOfRange.new(limit_enable, parameters)
             |> DoubleOutOfRange.execute(@recovery_now)

    alarm
  end

  test "starts a fresh off-normal delay after the condition clears" do
    {algorithm, state, normal, high} = interrupted_delay_fixture(60)
    assert {:delayed_event, pending} = algorithm.execute(state)
    assert {:delayed_event, ^pending} = algorithm.execute(pending)

    # Model a deadline which has elapsed between evaluations without changing
    # the system clock or waiting for a real 60-second delay
    expired = %{pending | dt_offnormal: DateTime.add(DateTime.utc_now(), -60)}

    assert {:no_event, %{dt_offnormal: nil, dt_normal: nil} = cleared} =
             expired
             |> algorithm.update(monitored_value: normal)
             |> algorithm.execute()

    result =
      cleared
      |> algorithm.update(monitored_value: high)
      |> algorithm.execute()

    assert {:delayed_event, %{current_state: :normal}} = result
  end

  test "starts a fresh normal delay after recovery is interrupted" do
    {algorithm, state, normal, high} = interrupted_delay_fixture(0)
    assert {:event, alarm, _notification} = algorithm.execute(state)
    parameters = %{alarm.parameters | time_delay_normal: 60}

    assert {:delayed_event, pending} =
             alarm
             |> algorithm.update(parameters: parameters, monitored_value: normal)
             |> algorithm.execute()

    expired = %{pending | dt_normal: DateTime.add(DateTime.utc_now(), -60)}

    assert {:no_event, %{dt_normal: nil} = interrupted} =
             expired
             |> algorithm.update(monitored_value: high)
             |> algorithm.execute()

    result =
      interrupted
      |> algorithm.update(monitored_value: normal)
      |> algorithm.execute()

    assert {:delayed_event, %{current_state: :high_limit}} = result
  end

  test "setting a pending offnormal delay to zero takes effect immediately" do
    {algorithm, state, _normal, _high} = interrupted_delay_fixture(60)
    assert {:delayed_event, pending} = algorithm.execute(state)
    parameters = %{pending.parameters | time_delay: 0}

    assert {:event, finished, _notification} =
             pending
             |> algorithm.update(parameters: parameters)
             |> algorithm.execute()

    assert finished.current_state == :high_limit
    assert finished.dt_offnormal == nil
    assert finished.dt_normal == nil
  end

  test "setting a pending normal delay to zero takes effect immediately" do
    {algorithm, state, normal, _high} = interrupted_delay_fixture(0)
    assert {:event, alarm, _notification} = algorithm.execute(state)

    assert {:delayed_event, pending} =
             alarm
             |> algorithm.update(monitored_value: normal)
             |> algorithm.execute()

    parameters = %{pending.parameters | time_delay_normal: 0}

    assert {:event, finished, _notification} =
             pending
             |> algorithm.update(parameters: parameters)
             |> algorithm.execute()

    assert finished.current_state == :normal
    assert finished.dt_offnormal == nil
    assert finished.dt_normal == nil
  end

  defp interrupted_delay_fixture(delay) do
    state =
      DoubleOutOfRange.new(
        11.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: 0.0,
          high_limit: 10.0,
          deadband: 1.0,
          time_delay: delay,
          time_delay_normal: 60
        }
      )

    {DoubleOutOfRange, state, 5.0, 11.0}
  end

  test "execute/2 starts and expires the delay using the supplied sample" do
    state =
      DoubleOutOfRange.new(
        3.0,
        %LimitEnable{low_limit_enable: true, high_limit_enable: true},
        %Params{
          low_limit: -2.0,
          high_limit: 7.0,
          deadband: 2.0,
          time_delay: 1,
          time_delay_normal: nil
        }
      )

    new_state = %{state | monitored_value: 7.1}
    now = ~U[2026-01-01 12:00:00Z]
    deadline = DateTime.add(now, 1, :second)

    assert {:delayed_event, %{dt_offnormal: ^deadline} = pending} =
             DoubleOutOfRange.execute(new_state, now)

    assert {:delayed_event, ^pending} = DoubleOutOfRange.execute(pending, now)

    assert {:event, %{current_state: :high_limit}, _notification} =
             DoubleOutOfRange.execute(pending, deadline)
  end
end
