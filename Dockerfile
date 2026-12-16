FROM elixir:1.17.3-otp-27
WORKDIR /app
RUN mix local.hex --force && mix local.rebar --force
COPY mix.exs mix.lock ./
RUN mix deps.get && mix deps.compile
COPY lib ./lib
COPY test ./test
RUN mix compile
CMD ["mix", "run", "--no-halt"]
