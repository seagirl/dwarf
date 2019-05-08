package Dwarf::Plugin::HTTP::Cache;
use Dwarf::Pragma;
use Dwarf::Util qw/add_method/;
use Carp qw/croak/;
use HTTP::Date;

sub init {
	my ($class, $c, $conf) = @_;
	$conf ||= {};

	my $cache_policy = $conf->{cache_policy} || 'no_cache';

	add_method($c, http_cache_policy => sub {
		my ($self, $value) = @_;

		if ($value) {
			$cache_policy = $value;
		}

		return $cache_policy;
	});

	$c->add_trigger('AFTER_DISPATCH' => sub {
		my ($self, $res) = @_;

		my $func_name = '_' . $cache_policy;

		if (my $func = Dwarf::Plugin::HTTP::Cache->can($func_name)) {
			$func->($self, $res);
			return;
		}

		croak $cache_policy, ': No such cache policy is defined.';
	});
}

sub _none {
	my ($c, $res) = @_;
	# Do nothing
}

sub _no_cache {
	my ($c, $res) = @_;

	$res->header('Pragma' => 'no-cache');
	$res->header('Cache-Control' => 'no-cache, no-store, must-revalidate');
	$res->header('Expires' => HTTP::Date::time2str(time - 24 * 60 * 60));
}

1;
