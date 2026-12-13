package Dwarf::Data::Validator;
use Dwarf::Pragma;
use Dwarf::Util qw/load_class/;
use Dwarf::Data::Validator::Core;
use Carp qw(croak);
use Data::Dumper;

sub validate {
	my ($class, $rules, $args, $opts) = @_;
	my ($package, $filename, $line, $func) = caller(0);

	$args //= {};
	$opts //= {};
	$opts->{convert_valueobject} //= 0;

	for my $key (keys %$rules) {
		my $value = $rules->{$key};

		unless (ref $value eq 'HASH') {
			my ($isa, $default) = split /\s*=\s*/, $value;
			$value = { isa => $isa };
			$value->{default} = $default if $default;
		}

		if ($value->{isa} =~ m/^(.+)\?$/) {
			$value->{isa} = $1 . '|Undef';
			$value->{optional} = 1;

			# Optional でデフォルト値がある場合、バリューが undef ならキー毎削除する
			delete $args->{$key} if $value->{default} and not defined $args->{$key};
		}

		# ViewModel を HashRef + rules に変換
		if ($opts->{convert_valueobject} and $value->{isa} =~ /^(Maybe\[)?App::ViewModel::/) {
			my $class_name = $value->{isa};
			my $optional = $class_name =~ /(Undef|Maybe|)/;
			$class_name =~ s/\|Undef//g;
			if ($class_name =~ /Maybe\[(.+)\]/) {
				$class_name = $1;
			}
			load_class($class_name);
			$value->{isa} = 'HashRef';
			$value->{optional} = 1 if $optional;
			$value->{rules} = $class_name->validation_rules_for_attributes;
		}

		# [ViewModel] を ArrayRef[HashRef] + rules に変換
		if ($opts->{convert_valueobject} and $value->{isa} =~ /^ArrayRef\[(App::ViewModel::.+)\]$/) {
			my $class_name = $1;
			my $optional = $class_name =~ /(Undef|Maybe|)/;
			$class_name =~ s/\|Undef//g;
			if ($class_name =~ /Maybe\[(.+)\]/) {
				$class_name = $1;
			}
			load_class($class_name);
			$value->{isa} = 'ArrayRef[HashRef]';
			$value->{optional} = 1 if $optional;
			$value->{rules} = $class_name->validation_rules_for_attributes;
		}

		if (ref $value->{rules} eq 'HASH') {
			my @args = ($args->{$key});
			@args = @{ $args->{$key} } if ref $args->{$key} eq 'ARRAY';

			for my $arg (@args) {
				# Recursive Support
				next unless ref $arg eq 'HASH';
				Dwarf::Data::Validator->validate($value->{rules}, $arg, $opts);
			}

			delete $value->{rules};
		}

		$rules->{$key} = $value;
	}

	my $validator = Dwarf::Data::Validator::Core->new(%$rules);
	my @ret = $validator->validate($args);

	if ($validator->has_errors) {
		my $errors = $validator->clear_errors;
		my $error = Dwarf::Data::Validator->handle_errors($package, $rules, $args, $errors);
		croak $error;
	}

	return wantarray ? @ret : \@ret;
}

sub handle_errors {
	my ($class, $package, $rules, $args, $errors) = @_;

	my @list;
	push @list, join "", map { $_->{message} } @$errors;
	push @list, '[Package] ' . $package;
	push @list, '[Rules] ' . Dumper($rules);
	push @list, '[Args] ' . Dumper($args);

	for my $i (0 .. 100) {
		my ($package, $filename, $line, $func) = caller($i);
		last unless $func;
		push @list, $func . " at line " . $line;
	}

	return join "\n", @list;
}

1;