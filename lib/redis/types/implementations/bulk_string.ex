defmodule Redis.Types.Implementations.BulkString do
  import Redis.Types.Helpers, only: [parse_length: 1, parse_scalar: 1]

  @enforce_keys [:value]
  defstruct [:value]

  @type t() :: %__MODULE__{
          value: String.t() | nil
        }

  @behaviour Redis.Types.Behaviour

  @prefix "$"

  @spec new(value :: String.t() | nil) :: t()
  def new(value) when is_binary(value) or is_nil(value) do
    %__MODULE__{value: value}
  end

  @impl true
  def decode(@prefix <> encoded) do
    with {_, true} <- {:valid_string, String.valid?(encoded)},
         {_, {:ok, {string_length, rest}}} <- {:parse_length, parse_length(encoded)},
         {_, {:ok, {string, rest}}} <- {:split_string, parse_scalar(rest)},
         {_, {:ok, string}} <- {:length_match, parse_string_with_length(string_length, string)} do
      {:ok, new(string), rest}
    else
      {:valid_string, false} ->
        {:error, {:invalid_string, encoded}}

      {:parse_length, {:error, error}} ->
        {:error, {:parse_length, error}}

      {:split_string, {:error, error}} ->
        {:error, {:split_string, error}}

      {:length_match, {:error, error}} ->
        {:error, {:length_mismatch, error}}
    end
  end

  def decode(invalid) when is_binary(invalid) do
    {:error, {:invalid_prefix, invalid}}
  end

  @impl true
  def prefix, do: @prefix

  @spec parse_string_with_length(string_length :: non_neg_integer() | nil, String.t()) ::
          {:ok, String.t() | nil} | {:error, any()}
  defp parse_string_with_length(nil, ""), do: {:ok, nil}

  defp parse_string_with_length(nil, non_empty) do
    {:error, {:non_empty_null, non_empty}}
  end

  defp parse_string_with_length(string_length, string)
       when is_integer(string_length) and string_length >= 0 and is_binary(string) do
    if byte_size(string) == string_length do
      {:ok, string}
    else
      {:error, {:invalid_string_length, {string_length, string}}}
    end
  end

  defimpl Redis.Types.Protocol do
    def to_term(%@for{value: value}), do: value

    def to_string(%@for{value: nil}) do
      "#{@for.prefix}#{-1}\r\n"
    end

    def to_string(%@for{value: value}) do
      string_length = byte_size(value)

      "#{@for.prefix()}#{string_length}\r\n#{value}\r\n"
    end
  end
end
