defmodule Redis.Types.Implementations.SimpleError do
  import Redis.Types.Helpers, only: [parse_scalar: 1]

  @enforce_keys [:value]
  defstruct [:value]

  @type t() :: %__MODULE__{
          value: String.t()
        }

  @behaviour Redis.Types.Behaviour

  @prefix "-"

  @spec new(value :: String.t()) :: t()
  def new(value) when is_binary(value) do
    IO.inspect(value, label: "Error")

    %__MODULE__{
      value: value
    }
  end

  @impl true
  def decode(@prefix <> encoded) do
    with {_, true} <- {:valid_string, String.valid?(encoded)},
         {_, {:ok, {string, rest}}} <- {:parse_scalar, parse_scalar(encoded)} do
      {:ok, new(string), rest}
    else
      {:valid_string, false} ->
        {:error, {:invalid_string, encoded}}

      {:parse_scalar, {:error, error}} ->
        {:error, {:parse_scalar, error}}
    end
  end

  def decode(invalid) when is_binary(invalid) do
    {:error, {:invalid_prefix, invalid}}
  end

  @impl true
  def prefix, do: @prefix

  defimpl Redis.Types.Protocol do
    def to_term(%@for{value: value}), do: value

    def to_string(%@for{value: value}) do
      "#{@for.prefix()}#{value}\r\n"
    end
  end
end
