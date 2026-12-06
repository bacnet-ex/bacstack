defmodule BACnet.Protocol.BACnetDateTest do
  alias BACnet.Protocol.BACnetDate

  use ExUnit.Case, async: true

  @moduletag :protocol_data_structures

  doctest BACnetDate

  test "compare date eq" do
    date1 = BACnetDate.utc_today()
    assert :eq = BACnetDate.compare(date1, date1)
  end

  test "compare date lt" do
    date1 = BACnetDate.utc_today()
    date2 = BACnetDate.from_date(Date.add(BACnetDate.to_date!(date1), 60))
    assert :lt = BACnetDate.compare(date1, date2)
  end

  test "compare date gt" do
    date1 = BACnetDate.utc_today()
    date2 = BACnetDate.from_date(Date.add(BACnetDate.to_date!(date1), -60))
    assert :gt = BACnetDate.compare(date1, date2)
  end

  test "encode date" do
    date = BACnetDate.utc_today()

    assert {:ok, [date: ^date]} = BACnetDate.encode(date)
  end

  test "parse date" do
    date = BACnetDate.utc_today()

    assert {:ok, {^date, []}} = BACnetDate.parse(date: date)
  end

  test "parse invalid date" do
    assert {:error, :invalid_tags} = BACnetDate.parse([])
  end

  test "from date" do
    dt = Date.utc_today()
    weekday = Date.day_of_week(dt)

    assert %BACnetDate{
             day: dt.day,
             month: dt.month,
             year: dt.year,
             weekday: weekday
           } == BACnetDate.from_date(dt)
  end

  test "to date" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dt} = BACnetDate.to_date(bdt)
  end

  test "to date unspecified year" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dt} = BACnetDate.to_date(%{bdt | year: :unspecified})
  end

  test "to date unspecified month" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dt} = BACnetDate.to_date(%{bdt | month: :unspecified})
  end

  test "to date even month" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    dt2 = %{
      dt
      | month:
          if(rem(dt.month, 2) == 0,
            do: dt.month,
            else: if(dt.month == 1, do: 12, else: dt.month - 1)
          )
    }

    dt2 =
      if Date.compare(dt2, Date.end_of_month(dt2)) == :gt do
        Date.end_of_month(dt2)
      else
        dt2
      end

    assert {:ok, ^dt2} = BACnetDate.to_date(%{bdt | month: :even, weekday: :unspecified})
  end

  test "to date even month - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2023-02-28]} =
             BACnetDate.to_date(%{bdt | month: :even, weekday: :unspecified}, dt)
  end

  test "to date even month - fixed date leap day" do
    dt = ~D[2020-03-31]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2020-02-29]} =
             BACnetDate.to_date(%{bdt | month: :even, weekday: :unspecified}, dt)
  end

  test "to date even month - fixed date unspecified year previous month" do
    dt = ~D[2023-01-28]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2022-12-28]} =
             BACnetDate.to_date(
               %{bdt | year: :unspecified, month: :even, weekday: :unspecified},
               dt
             )
  end

  test "to date even month - fixed date fixed year previous month" do
    dt = ~D[2023-01-28]
    bdt = BACnetDate.from_date(dt)

    assert {:error, :invalid_year_even_month_combination} =
             BACnetDate.to_date(%{bdt | month: :even, weekday: :unspecified}, dt)
  end

  test "to date odd month" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    dt2 = %{
      dt
      | month:
          if(rem(dt.month, 2) == 1,
            do: dt.month,
            else: if(dt.month == 1, do: 12, else: dt.month - 1)
          )
    }

    dt2 =
      if Date.compare(dt2, Date.end_of_month(dt2)) == :gt do
        Date.end_of_month(dt2)
      else
        dt2
      end

    assert {:ok, ^dt2} = BACnetDate.to_date(%{bdt | month: :odd, weekday: :unspecified})
  end

  test "to date odd month - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2023-03-31]} =
             BACnetDate.to_date(%{bdt | month: :odd, weekday: :unspecified}, dt)
  end

  test "to date odd month - fixed date leap day" do
    dt = ~D[2020-03-31]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2020-03-31]} =
             BACnetDate.to_date(%{bdt | month: :odd, weekday: :unspecified}, dt)
  end

  test "to date unspecified day" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dt} = BACnetDate.to_date(%{bdt | day: :unspecified})
  end

  test "to date even day" do
    dt = ~D[2026-01-02]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dt} = BACnetDate.to_date(%{bdt | day: :even, weekday: :unspecified}, dt)
  end

  test "to date rejects an even day on the first of the resolved month" do
    ref_date = ~D[2026-01-01]
    pattern = %BACnetDate{year: 2026, month: 1, day: :even, weekday: :unspecified}

    assert {:error, :invalid_date} = BACnetDate.to_date(pattern, ref_date)

    assert {:error, :invalid_date} =
             BACnetDate.to_date(%{pattern | year: :unspecified, month: :even}, ref_date)
  end

  test "to date even day - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2023-03-30]} ==
             BACnetDate.to_date(%{bdt | day: :even, weekday: :unspecified}, dt)
  end

  test "to date odd day" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert {:ok, if(rem(dt.day, 2) == 1, do: dt, else: Date.add(dt, -1))} ==
             BACnetDate.to_date(%{bdt | day: :odd, weekday: :unspecified})
  end

  test "to date odd day - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ~D[2023-03-31]} ==
             BACnetDate.to_date(%{bdt | day: :odd, weekday: :unspecified}, dt)
  end

  test "to date last day" do
    dt = Date.utc_today()
    dtl = Date.end_of_month(dt)
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dtl} = BACnetDate.to_date(%{bdt | day: :last})
  end

  test "to date last day with different reference year" do
    dt = Date.new!(2024, 2, 1)
    dtl = Date.end_of_month(dt)
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dtl} = BACnetDate.to_date(%{bdt | day: :last}, Date.new!(2025, 2, 1))
  end

  test "to date last day - fixed date" do
    dt = ~D[2023-02-27]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, Date.end_of_month(dt)} == BACnetDate.to_date(%{bdt | day: :last}, dt)
  end

  test "to date last day - fixed date leap day" do
    dt = ~D[2020-02-27]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, Date.end_of_month(dt)} == BACnetDate.to_date(%{bdt | day: :last}, dt)
  end

  test "to date last day - unspecified year" do
    dt = ~D[2023-02-27]
    bdt = BACnetDate.from_date(dt)

    assert {:ok, Date.end_of_month(dt)} ==
             BACnetDate.to_date(%{bdt | year: :unspecified, day: :last}, dt)
  end

  test "to date unspecified weekday" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert {:ok, ^dt} = BACnetDate.to_date(%{bdt | weekday: :unspecified})
  end

  test "to date invalid date bubbles up error" do
    assert {:error, :invalid_date} =
             BACnetDate.to_date(%BACnetDate{year: 2025, month: 2, day: 31, weekday: 5})

    assert {:error, :invalid_date} =
             BACnetDate.to_date(%BACnetDate{year: 2025, month: 2, day: 31, weekday: :unspecified})
  end

  test "to date odd month and even day with specific weekday" do
    date = ~D[2026-11-08]
    pattern = %BACnetDate{year: 2026, month: :odd, day: :even, weekday: 7}

    assert {:ok, ^date} = BACnetDate.to_date(pattern, ~D[2026-12-11])
  end

  test "to date even month and odd day with specific weekday" do
    date = ~D[2026-10-01]
    pattern = %BACnetDate{year: 2026, month: :even, day: :odd, weekday: 4}

    assert {:ok, ^date} = BACnetDate.to_date(pattern, ~D[2026-11-10])
    assert {:ok, ~D[2026-10-08]} = BACnetDate.to_date(%{pattern | day: :even}, ~D[2026-11-10])
  end

  test "to date finds a later matching weekday when there is no earlier match in the month" do
    pattern = %BACnetDate{year: 2026, month: :odd, day: :even, weekday: 7}

    assert {:ok, ~D[2026-11-08]} = BACnetDate.to_date(pattern, ~D[2026-12-01])
  end

  test "to date keeps the specified day when resolving an even month and weekday" do
    pattern = %BACnetDate{year: 2026, month: :even, day: 8, weekday: 4}

    assert {:ok, ~D[2026-10-08]} = BACnetDate.to_date(pattern, ~D[2026-11-10])
    assert {:error, :invalid_date} = BACnetDate.to_date(%{pattern | day: 9}, ~D[2026-11-10])
  end

  test "to date!" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert ^dt = BACnetDate.to_date!(bdt)
  end

  test "to date! unspecified year" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert ^dt = BACnetDate.to_date!(%{bdt | year: :unspecified})
  end

  test "to date! unspecified month" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert ^dt = BACnetDate.to_date!(%{bdt | month: :unspecified})
  end

  test "to date! even month" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    dt2 = %{
      dt
      | month:
          if(rem(dt.month, 2) == 0,
            do: dt.month,
            else: if(dt.month == 1, do: 12, else: dt.month - 1)
          )
    }

    dt2 =
      if Date.compare(dt2, Date.end_of_month(dt2)) == :gt do
        Date.end_of_month(dt2)
      else
        dt2
      end

    assert ^dt2 = BACnetDate.to_date!(%{bdt | month: :even, weekday: :unspecified})
  end

  test "to date! even month - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert ~D[2023-02-28] = BACnetDate.to_date!(%{bdt | month: :even, weekday: :unspecified}, dt)
  end

  test "to date! even month - fixed date leap day" do
    dt = ~D[2020-03-31]
    bdt = BACnetDate.from_date(dt)

    assert ~D[2020-02-29] = BACnetDate.to_date!(%{bdt | month: :even, weekday: :unspecified}, dt)
  end

  test "to date! odd month" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    dt2 = %{
      dt
      | month:
          if(rem(dt.month, 2) == 1,
            do: dt.month,
            else: if(dt.month == 1, do: 12, else: dt.month - 1)
          )
    }

    dt2 =
      if Date.compare(dt2, Date.end_of_month(dt2)) == :gt do
        Date.end_of_month(dt2)
      else
        dt2
      end

    assert ^dt2 = BACnetDate.to_date!(%{bdt | month: :odd, weekday: :unspecified})
  end

  test "to date! odd month - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert ~D[2023-03-31] = BACnetDate.to_date!(%{bdt | month: :odd, weekday: :unspecified}, dt)
  end

  test "to date! odd month - fixed date leap day" do
    dt = ~D[2020-03-31]
    bdt = BACnetDate.from_date(dt)

    assert ~D[2020-03-31] = BACnetDate.to_date!(%{bdt | month: :odd, weekday: :unspecified}, dt)
  end

  test "to date! unspecified day" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert ^dt = BACnetDate.to_date!(%{bdt | day: :unspecified})
  end

  test "to date! raises for an even day on the first of the month" do
    ref_date = ~D[2026-12-01]
    pattern = %BACnetDate{year: 2026, month: 12, day: :even, weekday: :unspecified}

    assert_raise RuntimeError, "Can not convert BACnetDate to Date, reason: :invalid_date", fn ->
      BACnetDate.to_date!(pattern, ref_date)
    end
  end

  test "to date! even day - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert ~D[2023-03-30] ==
             BACnetDate.to_date!(%{bdt | day: :even, weekday: :unspecified}, dt)
  end

  test "to date! odd day" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert if(rem(dt.day, 2) == 1, do: dt, else: Date.add(dt, -1)) ==
             BACnetDate.to_date!(%{bdt | day: :odd, weekday: :unspecified})
  end

  test "to date! odd day - fixed date" do
    dt = ~D[2023-03-31]
    bdt = BACnetDate.from_date(dt)

    assert ~D[2023-03-31] ==
             BACnetDate.to_date!(%{bdt | day: :odd, weekday: :unspecified}, dt)
  end

  test "to date! last day" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert Date.end_of_month(dt) == BACnetDate.to_date!(%{bdt | day: :last})
  end

  test "to date! last day - fixed date" do
    dt = ~D[2023-02-27]
    bdt = BACnetDate.from_date(dt)

    assert Date.end_of_month(dt) == BACnetDate.to_date!(%{bdt | day: :last}, dt)
  end

  test "to date! last day - fixed date leap day" do
    dt = ~D[2020-02-27]
    bdt = BACnetDate.from_date(dt)

    assert Date.end_of_month(dt) == BACnetDate.to_date!(%{bdt | day: :last}, dt)
  end

  test "to date! unspecified weekday" do
    dt = Date.utc_today()
    bdt = BACnetDate.from_date(dt)

    assert ^dt = BACnetDate.to_date!(%{bdt | weekday: :unspecified})
  end

  test "specific date" do
    base_date = BACnetDate.utc_today()
    assert true == BACnetDate.specific?(base_date)
    assert true == BACnetDate.specific?(BACnetDate.from_date(Date.utc_today()))
    assert false == BACnetDate.specific?(%{base_date | year: :unspecified})
    assert false == BACnetDate.specific?(%{base_date | month: :unspecified})
    assert false == BACnetDate.specific?(%{base_date | month: :even})
    assert false == BACnetDate.specific?(%{base_date | month: :odd})
    assert false == BACnetDate.specific?(%{base_date | day: :unspecified})
    assert false == BACnetDate.specific?(%{base_date | day: :even})
    assert false == BACnetDate.specific?(%{base_date | day: :odd})
    assert true == BACnetDate.specific?(%{base_date | day: :last})
    assert false == BACnetDate.specific?(%{base_date | weekday: :unspecified})
  end

  test "fully specific date" do
    base_date = BACnetDate.utc_today()
    assert true == BACnetDate.fully_specific?(base_date)
    assert true == BACnetDate.fully_specific?(BACnetDate.from_date(Date.utc_today()))
    assert false == BACnetDate.fully_specific?(%{base_date | year: :unspecified})
    assert false == BACnetDate.fully_specific?(%{base_date | month: :unspecified})
    assert false == BACnetDate.fully_specific?(%{base_date | month: :even})
    assert false == BACnetDate.fully_specific?(%{base_date | month: :odd})
    assert false == BACnetDate.fully_specific?(%{base_date | day: :unspecified})
    assert false == BACnetDate.fully_specific?(%{base_date | day: :even})
    assert false == BACnetDate.fully_specific?(%{base_date | day: :odd})
    assert false == BACnetDate.fully_specific?(%{base_date | day: :last})
    assert false == BACnetDate.fully_specific?(%{base_date | weekday: :unspecified})
  end

  test "utc today date" do
    dt = Date.utc_today()
    day = dt.day
    month = dt.month
    year = dt.year
    weekday = Date.day_of_week(dt)

    assert %BACnetDate{
             day: ^day,
             month: ^month,
             year: ^year,
             weekday: ^weekday
           } = BACnetDate.utc_today()
  end

  test "valid date" do
    base_date = BACnetDate.utc_today()
    assert true == BACnetDate.valid?(base_date)
    assert true == BACnetDate.valid?(%{base_date | year: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | month: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | month: :even, weekday: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | month: :odd, weekday: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | day: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | day: :even, weekday: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | day: :odd, weekday: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | day: :last, weekday: :unspecified})
    assert true == BACnetDate.valid?(%{base_date | weekday: :unspecified})
    assert true == BACnetDate.valid?(BACnetDate.from_date(Date.utc_today()))
  end

  test "invalid date" do
    assert false ==
             BACnetDate.valid?(%BACnetDate{year: :hello, month: :odd, day: :odd, weekday: 1})

    assert false ==
             BACnetDate.valid?(%BACnetDate{year: 2000, month: :hello, day: :odd, weekday: 1})

    assert false ==
             BACnetDate.valid?(%BACnetDate{
               year: :unspecified,
               month: :odd,
               day: :hello,
               weekday: 1
             })

    assert false ==
             BACnetDate.valid?(%BACnetDate{
               year: :unspecified,
               month: :odd,
               day: :odd,
               weekday: :odd
             })

    assert false == BACnetDate.valid?(%BACnetDate{year: 2026, month: 12, day: 6, weekday: 1})
    refute BACnetDate.valid?(%BACnetDate{year: 2026, month: 2, day: 29, weekday: :unspecified})
  end

  test "recurring dates with a weekday are valid independently of today's date" do
    pattern = %BACnetDate{year: :unspecified, month: :unspecified, day: :unspecified, weekday: 1}

    assert BACnetDate.valid?(pattern)
    assert BACnetDate.valid?(%{pattern | weekday: 7})
    assert BACnetDate.valid?(%{pattern | month: 12, day: 25, weekday: 4})
  end
end
