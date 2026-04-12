defmodule Server.Command.Base do
  defmacro __using__(opts) do
    opts = Keyword.validate!(opts, [:commands])

    commands = opts |> Keyword.fetch!(:commands) |> List.wrap()

    quote bind_quoted: [commands: commands, module: __MODULE__] do
      @commands commands

      @behaviour Server.Command
      @before_compile module

      @impl true
      def commands, do: @commands
    end
  end

  defmacro __before_compile__(env) do
    if not Module.defines?(env.module, {:execute, 3}) do
      raise CompileError,
        file: env.file,
        line: env.line,
        description: """
          Expected #{inspect(env.module)} to define at least one execute/3 clause.

          Example:

              @impl true
              def execute(client, @command, args) do
                ...
              end
        """
    end

    commands = Module.get_attribute(env.module, :commands)

    Enum.map(commands, fn command ->
      quote do
        def execute(_client, unquote(command), _args) do
          {:error, :invalid_arguments}
        end
      end
    end)

    quote do
      def execute(_client, _command, _args) do
        {:error, :invalid_command}
      end
    end
  end
end
