#!/usr/bin/env perl

use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname);

our @ENTRIES;

my $script_dir = dirname(abs_path($0));
my $build_script = "$script_dir/build.pl";
die "Cannot find build.pl at $build_script\n" unless -f $build_script;

my @build_args = @ARGV;
my $build_type = 'FOSS';
for (my $i = 0; $i < @build_args; $i++) {
    if ($build_args[$i] eq '--build-type' && defined $build_args[$i + 1]) {
        $build_type = uc $build_args[++$i];
    } elsif ($build_args[$i] =~ /^--build-type=(.+)$/) {
        $build_type = uc $1;
    }
}

my $package_filter = $ENV{ENV_PACKAGE_INCLUDE} // '';
if ($package_filter eq '') {
    exec {$^X} $^X, $build_script, @ARGV
      or die "Could not start build.pl: $!\n";
}

sub load_entries {
    my ($relative_path) = @_;
    my $path = "$script_dir/$relative_path";
    die "Required file not found: $path\n" unless -f $path;

    @ENTRIES = ();
    my $result = do $path;
    die "Could not load $path: $@ $!\n" unless defined $result;
    return [@ENTRIES];
}

my $packages = load_entries("instructions/${build_type}_package_list.pl");
my $repo_entries = load_entries("instructions/${build_type}_repo_list.pl");
my $map_entries = load_entries('instructions/package_repo_map.pl');

my %package_map;
for my $entry (@$map_entries) {
    my $name = $entry->{package};
    die "Mapping entry is missing package name\n" unless defined $name && $name ne '';
    die "Duplicate mapping for package '$name'\n" if exists $package_map{$name};
    die "Mapping for '$name' must have source_repos as a hash\n"
      unless ref($entry->{source_repos}) eq 'HASH';
    $package_map{$name} = $entry;
}

my @patterns = split /,/, $package_filter;
my @selected_packages = grep {
    my $package = $_;
    scalar grep { $package =~ /$_/ } @patterns;
} @$packages;
die "ENV_PACKAGE_INCLUDE '$package_filter' matched no $build_type packages\n"
  unless @selected_packages;

my %available_repos = map { $_->{name} => 1 } @$repo_entries;
my (%required_repos, %visiting, %visited);
my $collect_package;
$collect_package = sub {
    my ($package) = @_;
    return if $visited{$package};
    die "Circular package dependency involving '$package'\n" if $visiting{$package};

    my $entry = $package_map{$package}
      or die "No source repository mapping for selected/dependent package '$package'\n";
    $visiting{$package} = 1;

    for my $repo (keys %{ $entry->{source_repos} }) {
        die "Mapping for '$package' references '$repo', absent from the $build_type repo list\n"
          unless $available_repos{$repo};
        $required_repos{$repo} = 1;
    }

    my $dependencies = $entry->{package_dependencies} // [];
    die "package_dependencies for '$package' must be an array\n"
      unless ref($dependencies) eq 'ARRAY';
    $collect_package->($_) for @$dependencies;

    delete $visiting{$package};
    $visited{$package} = 1;
};
$collect_package->($_) for @selected_packages;

my @forward_args;
my @existing_exclusions;
for (my $i = 0; $i < @ARGV; $i++) {
    if ($ARGV[$i] eq '--exclude-git-repos') {
        push @existing_exclusions, split /,/, ($ARGV[++$i] // '');
    } elsif ($ARGV[$i] =~ /^--exclude-git-repos=(.*)$/) {
        push @existing_exclusions, split /,/, $1;
    } else {
        push @forward_args, $ARGV[$i];
    }
}

# Preserve an exclusion configured in config.build as well as CLI exclusions.
my $config_build = "$script_dir/config.build";
if (-f $config_build) {
    open my $fh, '<', $config_build or die "Cannot read $config_build: $!\n";
    while (my $line = <$fh>) {
        $line =~ s/#.*$//;
        if ($line =~ /^\s*EXCLUDE_GIT_REPOS\s*=\s*(.*?)\s*$/) {
            push @existing_exclusions, split /,/, $1;
        }
    }
    close $fh;
}

my %explicitly_excluded = map { $_ => 1 } grep { $_ ne '' } @existing_exclusions;
for my $repo (sort keys %required_repos) {
    die "Required repo '$repo' is explicitly excluded by build configuration\n"
      if $explicitly_excluded{$repo};
}

my %excluded_repos = %explicitly_excluded;
$excluded_repos{$_->{name}} = 1
  for grep { !$required_repos{ $_->{name} } } @$repo_entries;
my $exclude_csv = join ',', sort keys %excluded_repos;

print "Package mapping selected: ", join(', ', @selected_packages), "\n";
print "Required source repos: ",
  (keys %required_repos ? join(', ', sort keys %required_repos) : '(none)'), "\n";
print "Excluded source repos: ",
  (length($exclude_csv) ? $exclude_csv : '(none)'), "\n";

exec {$^X} $^X, $build_script, @forward_args, "--exclude-git-repos=$exclude_csv"
  or die "Could not start build.pl: $!\n";
