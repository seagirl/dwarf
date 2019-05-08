use Dwarf::Pragma;
use Dwarf;
use Test::More;

subtest 'invalid' => sub {
	my $c = Dwarf->new();
	$c->load_plugin('HTTP::Cache' => { cache_policy => 'hogehoge' });

	eval {
		$c->call_before_trigger;
		$c->call_after_trigger;
	};

	ok $@, '[croak] ' . $@;
};

subtest 'none' => sub {
	my $c = Dwarf->new();
	$c->load_plugin('HTTP::Cache' => { cache_policy => 'none' });

	$c->call_before_trigger;
	$c->call_after_trigger;

	ok !$c->res->header('expires'), 'expires';
	ok !$c->res->header('pragma'), 'pragma';
	ok !$c->res->header('cache-control'), 'cache-control';
};

subtest 'no_cache' => sub {
	my $c = Dwarf->new();
	$c->load_plugin('HTTP::Cache' => { cache_policy => 'no_cache' });

	$c->call_before_trigger;
	$c->call_after_trigger;

	ok $c->res->header('expires'), 'expires';
	is $c->res->header('pragma'), 'no-cache', 'pragma';
	is $c->res->header('cache-control'), 'no-cache, no-store, must-revalidate', 'cache-control';
};

subtest 'http_cache_policy' => sub {
	my $c = Dwarf->new();
	$c->load_plugin('HTTP::Cache' => { cache_policy => 'hogehoge' });

	is $c->http_cache_policy, 'hogehoge', 'get http_cache_policy';
	is $c->http_cache_policy('no_cache'), 'no_cache', 'set http_cache_policy';

	$c->call_before_trigger;
	$c->call_after_trigger;

	ok $c->res->header('expires'), 'expires';
	is $c->res->header('pragma'), 'no-cache', 'pragma';
	is $c->res->header('cache-control'), 'no-cache, no-store, must-revalidate', 'cache-control';
};

done_testing;
