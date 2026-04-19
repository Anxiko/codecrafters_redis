defmodule Redis.Types.Implementations.Array do
  alias Redis.Types

  import Redis.Types.Helpers, only: [parse_length: 1, parse_many_values: 2]

  @enforce_keys [:value]
  defstruct [:value]

  @prefix "*"
  @null_array "-1\r\n"

  @type t() :: %__MODULE__{
          value: list(Types.t()) | nil
        }

  @behaviour Redis.Types.Behaviour

  @spec new(value :: list(Types.t()) | nil) :: Redis.Types.Implementations.Array.t()
  def new(value) when is_list(value) or is_nil(value) do
    %__MODULE__{value: value}
  end

  @impl true
  def decode(@prefix <> @null_array <> rest), do: {:ok, new(nil), rest}

  def decode(@prefix <> encoded) do
    with {_, true} <- {:valid_string, String.valid?(encoded)},
         {_, {:ok, {count, rest}}} when is_integer(count) <-
           {:parse_length, parse_length(encoded)},
         {_, {:ok, values, rest}} <- {:parse_values, parse_many_values(rest, count)} do
      {:ok, new(values), rest}
    else
      {:valid_string, false} ->
        {:error, {:invalid_string, encoded}}

      {:parse_length, {:ok, {nil, _rest}}} ->
        {:error, {:parse_length, :null_length}}

      {:parse_length, {:error, error}} ->
        {:error, {:parse_length, error}}

      {:parse_values, {:error, error}} ->
        {:error, {:parse_values, error}}
    end
  end

  def decode(invalid) when is_binary(invalid) do
    {:error, {:invalid_prefix, invalid}}
  end

  def string_null_array, do: @prefix <> @null_array

  @impl true
  def prefix, do: @prefix

  defimpl Redis.Types.Protocol do
    def to_term(%@for{value: nil}), do: nil

    def to_term(%@for{value: value}), do: Enum.map(value, &Redis.Types.Protocol.to_term/1)

    def to_string(%@for{value: nil}), do: @for.string_null_array()

    def to_string(%@for{value: value}) do
      count = length(value)

      body = Enum.map(value, &Redis.Types.Protocol.to_string/1)

      "#{@for.prefix()}#{count}\r\n#{body}"
    end
  end
end
