use Dwarf::Pragma;
use Dwarf;
use Test::More;

subtest 'invalid' => sub {
	my $c = Dwarf->new();
	$c->load_plugin('HTTP::Cache' => { cache_policy => 'hogehoge' });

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

done_testing;
