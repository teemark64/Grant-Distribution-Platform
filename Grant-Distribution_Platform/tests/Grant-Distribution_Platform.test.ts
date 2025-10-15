import { describe, expect, it, beforeEach } from 'vitest';
import { Cl } from '@stacks/transactions';

const accounts = simnet.getAccounts();
const deployer = accounts.get('deployer')!;
const recipient = accounts.get('wallet_1')!;
const reviewer1 = accounts.get('wallet_2')!;
const reviewer2 = accounts.get('wallet_3')!;

describe('Grant Distribution Platform', () => {
  beforeEach(() => {
    simnet.setEpoch('3.0');
  });

  describe('Grant Creation', () => {
    it('creates a grant successfully', () => {
      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'create-grant',
        [
          Cl.principal(recipient),
          Cl.stringAscii('Research Grant'),
          Cl.stringAscii('Funding for blockchain research'),
          Cl.uint(1000000),
          Cl.uint(3)
        ],
        deployer
      );
      
      expect(result).toBeOk(Cl.uint(1));
    });

    it('fails with invalid amount', () => {
      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'create-grant',
        [
          Cl.principal(recipient),
          Cl.stringAscii('Test Grant'),
          Cl.stringAscii('Description'),
          Cl.uint(0),
          Cl.uint(3)
        ],
        deployer
      );
      
      expect(result).toBeErr(Cl.uint(103));
    });

    it('fails with too many milestones', () => {
      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'create-grant',
        [
          Cl.principal(recipient),
          Cl.stringAscii('Test Grant'),
          Cl.stringAscii('Description'),
          Cl.uint(1000000),
          Cl.uint(11)
        ],
        deployer
      );
      
      expect(result).toBeErr(Cl.uint(109));
    });
  });

  describe('Grant Funding', () => {
    it('funds a grant successfully', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'), 
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'fund-grant',
        [Cl.uint(1)],
        deployer
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it('fails to fund non-existent grant', () => {
      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'fund-grant',
        [Cl.uint(999)],
        deployer
      );
      
      expect(result).toBeErr(Cl.uint(101));
    });
  });

  describe('Milestone Management', () => {
    it('adds milestone to grant', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'add-milestone',
        [
          Cl.uint(1),
          Cl.uint(1),
          Cl.stringAscii('Complete research phase'),
          Cl.uint(500000)
        ],
        recipient
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it('submits milestone proof', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'add-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.stringAscii('Phase 1'), Cl.uint(500000)],
        recipient
      );
      
      simnet.callPublicFn('grant-distribution', 'fund-grant',
        [Cl.uint(1)], deployer
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'submit-milestone',
        [
          Cl.uint(1),
          Cl.uint(1),
          Cl.stringAscii('https://proof.com/milestone1')
        ],
        recipient
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });
  });

  describe('Reviewer Management', () => {
    it('adds reviewer successfully', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'add-reviewer',
        [Cl.uint(1), Cl.principal(reviewer1)],
        deployer
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it('fails when non-owner adds reviewer', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'add-reviewer',
        [Cl.uint(1), Cl.principal(reviewer2)],
        recipient
      );
      
      expect(result).toBeErr(Cl.uint(100));
    });
  });

  describe('Milestone Voting', () => {
    it('votes on milestone', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'add-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.stringAscii('Phase 1'), Cl.uint(500000)],
        recipient
      );
      
      simnet.callPublicFn('grant-distribution', 'fund-grant',
        [Cl.uint(1)], deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'submit-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.stringAscii('proof.com')],
        recipient
      );
      
      simnet.callPublicFn('grant-distribution', 'add-reviewer',
        [Cl.uint(1), Cl.principal(reviewer1)], deployer
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'vote-on-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.bool(true)],
        reviewer1
      );
      
      expect(result).toBeOk(Cl.bool(true));
    });

    it('prevents duplicate voting', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'add-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.stringAscii('Phase 1'), Cl.uint(500000)],
        recipient
      );
      
      simnet.callPublicFn('grant-distribution', 'fund-grant',
        [Cl.uint(1)], deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'submit-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.stringAscii('proof.com')],
        recipient
      );
      
      simnet.callPublicFn('grant-distribution', 'add-reviewer',
        [Cl.uint(1), Cl.principal(reviewer1)], deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'vote-on-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.bool(true)], reviewer1
      );

      const { result } = simnet.callPublicFn(
        'grant-distribution',
        'vote-on-milestone',
        [Cl.uint(1), Cl.uint(1), Cl.bool(false)],
        reviewer1
      );
      
      expect(result).toBeErr(Cl.uint(111));
    });
  });

  describe('Read-Only Functions', () => {
    it('gets grant details', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );

      const { result } = simnet.callReadOnlyFn(
        'grant-distribution',
        'get-grant',
        [Cl.uint(1)],
        deployer
      );
      
      expect(result).toBeSome();
    });

    it('checks reviewer status', () => {
      simnet.callPublicFn('grant-distribution', 'create-grant',
        [Cl.principal(recipient), Cl.stringAscii('Grant'),
         Cl.stringAscii('Desc'), Cl.uint(1000000), Cl.uint(2)],
        deployer
      );
      
      simnet.callPublicFn('grant-distribution', 'add-reviewer',
        [Cl.uint(1), Cl.principal(reviewer1)], deployer
      );

      const { result } = simnet.callReadOnlyFn(
        'grant-distribution',
        'is-reviewer',
        [Cl.uint(1), Cl.principal(reviewer1)],
        deployer
      );
      
      expect(result).toBeBool(true);
    });

    it('gets platform stats', () => {
      const { result } = simnet.callReadOnlyFn(
        'grant-distribution',
        'get-platform-stats',
        [],
        deployer
      );
      
      expect(result).toBeTuple({
        'total-grants': Cl.uint(0),
        'total-funded': Cl.uint(0),
        'platform-fee': Cl.uint(250)
      });
    });
  });
});