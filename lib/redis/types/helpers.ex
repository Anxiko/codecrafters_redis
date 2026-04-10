defmodule Redis.Types.Helpers do
  @spec parse_length(encoded :: String.t()) ::
          {:ok, {non_neg_integer() | nil, String.t()}} | {:error, any()}
  def parse_length(encoded) when is_binary(encoded) do
    case Integer.parse(encoded) do
      {string_length, <<"\r\n", string::binary>>} when string_length >= 0 ->
        {:ok, {string_length, string}}

      {-1, <<"\r\n", string::binary>>} ->
        {:ok, {nil, string}}

      _ ->
        {:error, {:invalid_length, encoded}}
    end
  end

  @spec parse_scalar(encoded :: String.t()) ::
          {:ok, {scalar :: String.t(), rest :: String.t()}} | {:error, any()}
  def parse_scalar(encoded) do
    case String.split(encoded, "\r\n", parts: 2) do
      [scalar, rest] -> {:ok, {scalar, rest}}
      [_rest] -> {:error, {:no_separator, encoded}}
    end
  end

  @spec parse_many_values(String.t(), non_neg_integer()) ::
          {:ok, list(Redis.Types.t()), rest :: String.t()} | {:error, any()}
  def parse_many_values(encoded, count)
      when is_binary(encoded) and is_integer(count) and count >= 0 do
    parse_many_values(encoded, count, [])
  end

  defp parse_many_values(encoded, 0, acc), do: {:ok, Enum.reverse(acc), encoded}

  defp parse_many_values(encoded, count, acc) do
    case Redis.Types.parse(encoded) do
      {:ok, decoded, rest} ->
        parse_many_values(rest, count - 1, [decoded | acc])

      {:error, error} ->
        {:error, error}
    end
  end
end
