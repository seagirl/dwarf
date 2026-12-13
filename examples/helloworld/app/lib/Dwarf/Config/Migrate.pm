package Dwarf::Config::Migrate;
use Dwarf::Pragma;
use Scalar::Util qw/reftype/;

sub rewrite {
	my ($class, %args) = @_;
	my ($source, $config, $entries, $base_class) = @args{qw/source config entries base_class/};

	my @report;
	if ($source =~ /\$self->secret\b/) {
		return ($source, [{ path => '*', action => 'already' }]);
	}

	my @lines = split /\n/, $source, -1;

	my $parent_changed = 0;
	for (@lines) {
		$parent_changed = 1 if s/use parent 'Dwarf::Config';/use parent '$base_class';/;
	}
	push @report, { path => '*', action => 'parent', detail => $parent_changed ? "use parent '$base_class'" : "use parent が見つからない" };

	for my $entry (@$entries) {
		my @segments = split m{/}, $entry->{path};
		my ($exists, $value) = _lookup($config, @segments);
		push @report, $class->_apply(\@lines, \@segments, $exists, $value, $entry->{path});
	}

	return (join("\n", @lines), \@report);
}

sub _lookup {
	my ($node, @segments) = @_;
	for my $seg (@segments) {
		return (0, undef) unless ref $node;
		if (reftype($node) eq 'HASH') {
			return (0, undef) unless exists $node->{$seg};
			$node = $node->{$seg};
		} elsif (reftype($node) eq 'ARRAY') {
			return (0, undef) unless $seg =~ /^\d+$/ && $seg <= $#$node;
			$node = $node->[$seg];
		} else {
			return (0, undef);
		}
	}
	return (1, $node);
}

sub _apply {
	my ($class, $lines, $segments, $exists, $value, $path) = @_;
	my @parents = @$segments;
	my $key = pop @parents;

	my ($start, $end) = $class->_return_range($lines);
	return { path => $path, action => 'not_found', detail => 'return ( ... ) が見つからない' } unless defined $start;

	my $depth = 0;
	for my $seg (@parents) {
		my ($bs, $be, $one_line) = $class->_find_block($lines, $seg, $start, $end);
		if (!defined $bs) {
			if ($exists) {
				return { path => $path, action => 'not_found', detail => "ブロック $seg が見つからない" };
			}
			my $indent = $class->_inner_indent($lines, $start, $end);
			my @block = $class->_build_block($indent, [@parents[$depth .. $#parents], $key]);
			splice @$lines, $end, 0, @block;
			return { path => $path, action => 'add', detail => "ブロック " . join('/', @parents[$depth .. $#parents]) . " を追加" };
		}
		($start, $end) = $one_line ? ($bs, $bs) : ($bs + 1, $be);
		$depth++;
	}

	my $child_indent = $class->_child_indent($lines, $start, $end);
	for my $i ($start .. $end) {
		my $line = $lines->[$i];
		my $one_line = $start == $end;
		my $re = $one_line
			? qr/(\b\Q$key\E\s*=>\s*)('(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|undef)(?=\s*[,}])/
			: qr/^(\Q$child_indent\E\Q$key\E\s*=>\s*)('(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*"|undef)\s*,?\s*$/;
		next unless $line =~ $re;
		my ($prefix, $literal) = ($1, $2);

		return { path => $path, action => 'not_found', detail => '行はあるがデータに経路が無い' } unless $exists;

		my $actual = eval $literal;
		my $same = (!defined $actual && !defined $value) || (defined $actual && defined $value && $actual eq $value);
		return { path => $path, action => 'mismatch', detail => "行の値 $literal がデータと一致しない", line => $i + 1 } unless $same;

		$lines->[$i] =~ s/\Q$prefix$literal\E/$prefix\$self->secret/;
		return { path => $path, action => 'replace', line => $i + 1 };
	}

	return { path => $path, action => 'not_found', detail => "キー $key の行が見つからない (複数行の値など)" } if $exists;

	if ($start == $end) {
		$lines->[$start] =~ s/\}(,?\s*)$/ $key => \$self->secret }$1/;
		return { path => $path, action => 'add', detail => "$key を追加 (1 行ブロック)", line => $start + 1 };
	}
	my $indent = $class->_inner_indent($lines, $start, $end);
	splice @$lines, $end, 0, "$indent$key => \$self->secret,";
	return { path => $path, action => 'add', detail => "$key を追加", line => $end + 1 };
}

sub _return_range {
	my ($class, $lines) = @_;
	my ($start) = grep { $lines->[$_] =~ /^\s*return\s*\(\s*$/ } 0 .. $#$lines;
	return unless defined $start;
	my ($end) = grep { $lines->[$_] =~ /^\s*\);\s*$/ } $start + 1 .. $#$lines;
	return unless defined $end;
	return ($start + 1, $end);
}

sub _child_indent {
	my ($class, $lines, $start, $end) = @_;
	my $indent;
	for my $i ($start .. $end - 1) {
		next unless $lines->[$i] =~ /^(\s*)\S/;
		$indent = $1 if !defined $indent || length $1 < length $indent;
	}
	return $indent // '';
}

sub _find_block {
	my ($class, $lines, $seg, $start, $end) = @_;
	my $indent = $class->_child_indent($lines, $start, $end);
	for my $i ($start .. $end) {
		my $line = $lines->[$i];
		if ($line =~ /^\Q$indent\E\Q$seg\E\s*=>\s*\{\s*(?:#.*)?$/) {
			for my $j ($i + 1 .. $end) {
				return ($i, $j, 0) if $lines->[$j] =~ /^\Q$indent\E\},?\s*$/;
			}
			return;
		}
		return ($i, $i, 1) if $line =~ /^\Q$indent\E\Q$seg\E\s*=>\s*\{.*\},?\s*$/;
	}
	return;
}

sub _inner_indent {
	my ($class, $lines, $start, $end) = @_;
	for my $i ($start .. $end - 1) {
		return $1 if $lines->[$i] =~ /^(\s+)\S/;
	}
	my ($outer) = $lines->[$end] =~ /^(\s*)/;
	return $outer . "\t";
}

sub _build_block {
	my ($class, $indent, $segments) = @_;
	my @segs = @$segments;
	my $key = shift @segs;
	return ("$indent$key => \$self->secret,") unless @segs;
	return ("$indent$key => {", $class->_build_block("$indent\t", \@segs), "$indent},");
}

1;
