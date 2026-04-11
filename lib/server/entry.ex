defmodule Server.Entry do
  defstruct [:value, :inserted_at, :expiration]

  @type t() :: %__MODULE__{
          value: Redis.Types.t(),
          inserted_at: DateTime.t(),
          expiration: Duration.t() | nil
        }

  @spec new(value :: Redis.Types.t(), opts :: Keyword.t()) :: t()
  @spec new(value :: Redis.Types.t()) :: t()
  def new(value, opts \\ []) do
    opts = Keyword.validate!(opts, [:expiration])

    expiration =
      opts
      |> Keyword.get(:expiration)
      |> duration()

    %__MODULE__{
      value: value,
      inserted_at: DateTime.utc_now(),
      expiration: expiration
    }
  end

  @spec read(t() | nil, opts :: Keyword.t()) :: Redis.Types.t() | nil
  @spec read(t() | nil) :: Redis.Types.t() | nil
  def read(entry, opts \\ [])

  def read(nil, _opts), do: nil

  def read(%__MODULE__{} = entry, opts) do
    opts = Keyword.validate!(opts, [:current_datetime])
    now = Keyword.get_lazy(opts, :current_datetime, &DateTime.utc_now/0)

    if expired?(entry, now) do
      nil
    else
      entry.value
    end
  end

  @spec expired?(t(), DateTime.t()) :: boolean()
  def expired?(%__MODULE__{expiration: nil}, _now), do: false

  def expired?(%__MODULE__{} = entry, now) do
    expired_at = DateTime.shift(entry.inserted_at, entry.expiration)

    DateTime.after?(now, expired_at)
  end

  defp duration(nil), do: nil

  defp duration({:second, seconds}) when is_integer(seconds) and seconds >= 0 do
    Duration.new!(second: seconds)
  end

  defp duration({:millisecond, ms}) when is_integer(ms) and ms >= 0 do
    Duration.new!(microsecond: {ms * 1_000, 6})
  end
end
