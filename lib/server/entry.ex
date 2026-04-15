defmodule Server.Entry do
  defstruct [:value, :inserted_at, :expiration]

  @type duration() :: {:second | :millisecond, non_neg_integer()}

  @type t() :: %__MODULE__{
          value: Redis.Types.t(),
          inserted_at: DateTime.t(),
          expiration: Duration.t() | nil
        }

  @spec new(
          value :: Redis.Types.t(),
          opts :: [now: DateTime.t(), expiration: duration() | nil]
        ) :: t()
  @spec new(value :: Redis.Types.t()) :: t()
  def new(value, opts \\ []) do
    opts = Keyword.validate!(opts, [:expiration, :now])

    expiration =
      opts
      |> Keyword.get(:expiration)
      |> duration()

    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    %__MODULE__{
      value: value,
      inserted_at: now,
      expiration: expiration
    }
  end

  @spec validate(t() | nil, [now: DateTime.t()]) :: t() | nil
  def validate(entry, opts \\ [])

  def validate(nil, _opts), do: nil

  def validate(%__MODULE__{} = entry, opts) do
    opts = Keyword.validate!(opts, [:now])
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)

    if expired?(entry, now) do
      nil
    else
      entry
    end
  end

  @spec read(t() | nil) :: Redis.Types.t() | nil
  def read(entry)

  def read(nil), do: nil

  def read(%__MODULE__{} = entry) do
    entry.value
  end

  @spec expired?(t(), DateTime.t()) :: boolean()
  def expired?(%__MODULE__{expiration: nil}, _now), do: false

  def expired?(%__MODULE__{} = entry, now) do
    expired_at = DateTime.shift(entry.inserted_at, entry.expiration)

    DateTime.after?(now, expired_at)
  end

  @spec duration(duration() | nil) :: Duration.t()
  defp duration(nil), do: nil

  defp duration({:second, seconds}) when is_integer(seconds) and seconds >= 0 do
    Duration.new!(second: seconds)
  end

  defp duration({:millisecond, ms}) when is_integer(ms) and ms >= 0 do
    Duration.new!(microsecond: {ms * 1_000, 6})
  end
end
