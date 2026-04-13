defmodule Redis.Types.SimpleType do
  defmacro __using__(opts) do
    opts = Keyword.validate!(opts, [:prefix, :type, :type_guard])
    prefix = Keyword.fetch!(opts, :prefix)
    type = Keyword.fetch!(opts, :type)
    type_guard = Keyword.fetch!(opts, :type_guard)

    quote bind_quoted: [prefix: prefix, type: type, type_guard: type_guard] do
      @enforce_keys [:value]
      defstruct [:value]

      @prefix prefix

      @type t() :: %__MODULE__{
              value: unquote(type)
            }

      @behaviour Redis.Types.Behaviour

      def new(value) when unquote(type_guard)(value) do
        %__MODULE__{value: value}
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
  end
end
